---
type: design-note
title: Packaging and release
description: Why keel gained a CHANGELOG, a VERSION-driven release script, and a doctor that checks the live installation instead of the manifest
---

# Design note: keel could not be released, and could not be diagnosed

keel had a `VERSION` file, an install manifest, and no way to cut a release from either. It also
had `--status`, which reads `.specify/keel.json` and reports what was *recorded* at install time —
a manifest is a receipt, and a receipt cannot tell you the hooks stopped firing. Both gaps are
packaging, and both were found by reading a mature installer (`kirograph`, at v0.28.1 against
keel's 0.2.0) rather than by hitting them in anger.

## One version, one place

`VERSION` is the source of truth and `scripts/release.sh` never edits it. Bumping is an ordinary
commit; releasing is a separate act that reads what the commit already decided. That ordering is
what keeps a tag from disagreeing with the tree it points at.

The release notes are the `## [X.Y.Z]` section of `CHANGELOG.md`, extracted by `awk`. Not a summary
of it, not a regenerated log — the same bytes. Notes that are derived from the changelog cannot
drift from it, and a version with no section is a failed preflight rather than an empty release.

The changelog itself is scoped to what a **consuming project** sees: an artifact that lands in
`.specify/`, `.claude/`, `docs/` or `CLAUDE.md`, a gate that starts failing, a flag on
`bootstrap.sh`. keel's own tests and design notes do not get an entry. That is the same line
[`ci/rationale-check.mjs`](ci-server-side-gates.md) already draws between payload and everything
else, turned around to face the consumer.

Preflight refuses: a version that is not semver, a missing changelog section, a branch that is not
`main`, a dirty tree, a tag that already exists locally or on the remote, a red suite, a red gate.
Each of those has cost somebody a release. There is no package to publish — keel is clone-and-run —
so the artifact is the annotated tag plus a GitHub release, and `gh` is optional: without it the tag
still lands and the notes are printed to paste.

`notes` is a subcommand rather than an internal function so the extraction can be tested directly
and read by a human before a release. `--dry-run` runs every check and creates nothing.

## The doctor checks the installation, not the receipt

`--status` answers *which keel is recorded here*. `--doctor` answers *does that installation still
work*. Everything it looks at fails silently today:

- **hook executability** — a hook without its `+x` bit never fires. Claude Code does not complain;
  the enforcement simply stops, and the project keeps believing the phase gate is on. `_lib.mjs` is
  imported rather than spawned, so it is deliberately exempt.
- **`settings.json` validity** — invalid JSON means Claude Code ignores the *whole* file, so every
  hook goes off at once. Parsing it is the only way to know.
- **missing gates** — compared against the source clone, since the doctor is invoked through
  `bootstrap.sh` and therefore always has one.
- **packs versus the manifest** — recorded but absent is a half-applied update (fail); present but
  unrecorded means the manifest is lying about what this project runs (warn).
- **a stale `.specify/trivial`** — the marker widens the phase gate's door, so a forgotten one is a
  quietly weakened gate. The doctor mirrors the hook's TTL rather than inventing its own.
- **marker blocks** — a block missing its `END` swallows everything after it on the next
  `--force` carry-over, which is how a `CLAUDE.md` loses its tail.

Each check reports `ok | warn | fail | skip` and may carry a `fix`. `--fix` runs only the checks
that have one, then re-checks and prints the second pass — a repair that reports itself without
re-verifying is how a fixer starts lying. The exit code is 1 while anything still fails, so CI can
call it.

**Not everything gets a fix, on purpose.** A malformed marker block holds project-written content;
keel does not guess where the `END` belonged. A pack recorded but not installed needs its
`install.sh`, which is a bootstrap run, not a file copy. The rule is that a fix is automatic only
when keel owns the correct answer completely.

`--fix` without `--doctor` exits 2 instead of falling through to an install. A flag that reads as
"repair this" must never be the thing that writes a fresh installation over a directory.

## What this deliberately leaves out

No `uninit`. keel writes to `.specify/`, `.claude/`, `docs/`, `CLAUDE.md` and `AGENTS.md`, and a
remover that guesses which of those the project has since made its own is worse than no remover.
The marker blocks make a clean removal feasible, so it is a real next arc rather than a rejection.

No npm packaging, no 34 install targets, no `enableX` flag per feature. The six tested adapters and
the opt-in packs already cover the surface, and a flag per behavior is precisely the
over-configuration [the over-constraint audit](over-constraint-audit.md) argued against.

## Related

- [CI and server-side gates](ci-server-side-gates.md) — the payload/rationale line the changelog
  scope reuses
- [Install configuration](install-configuration.md) — `--configure`, and why the install path stays
  non-interactive
- [Living project docs](living-project-docs.md) — the marker blocks the doctor validates
