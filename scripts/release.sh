#!/usr/bin/env bash
# Cut a keel release: verify, tag, push, publish notes.
#
# The version comes from VERSION and nowhere else — this script never edits it. Bump VERSION in a
# normal commit, write the matching `## [X.Y.Z]` section in CHANGELOG.md, and then run this.
# The release notes ARE that section, so the changelog cannot drift from what was published.
#
# There is no package to publish (keel is a clone-and-run scaffolder), so the artifact is the tag
# plus the GitHub release. `gh` is optional: without it the tag is still created and pushed and the
# notes are printed for pasting.
#
#   scripts/release.sh              # cut the release
#   scripts/release.sh --dry-run    # run every check, print the notes, change nothing
#   scripts/release.sh notes [X.Y.Z]  # print one version's notes and stop (no checks, no effects)
set -euo pipefail

SELF="$(cd "$(dirname "$0")/.." && pwd)"
DRY=0
MODE="release"
case "${1:-}" in
  "") : ;;
  --dry-run) DRY=1 ;;
  notes) MODE="notes" ;;
  *) echo "[keel:release] unknown arg: $1" >&2; exit 2 ;;
esac

die() { echo "[keel:release] $1" >&2; exit 1; }
step() { echo "[keel:release] $1"; }

# The notes for a version are its CHANGELOG section, markers excluded. Extracting them is also the
# only piece worth calling on its own, so it is a subcommand: the release notes and the changelog
# cannot disagree, because they are the same text.
changelog_notes() {
  awk -v ver="$1" '
    $0 ~ "^## \\[" ver "\\]" { grab = 1; next }
    grab && /^## \[/            { exit }
    grab                         { print }
  ' "$SELF/CHANGELOG.md" | awk 'NF {found=1} found' | awk '{ lines[NR] = $0 } END { last = NR; while (last > 0 && lines[last] ~ /^[[:space:]]*$/) last--; for (i = 1; i <= last; i++) print lines[i] }'
}

if [ "$MODE" = "notes" ]; then
  [ -f "$SELF/CHANGELOG.md" ] || die "no CHANGELOG.md"
  WANT="${2:-$( [ -f "$SELF/VERSION" ] && head -n1 "$SELF/VERSION" | tr -d '[:space:]' )}"
  [ -n "$WANT" ] || die "no version given and no VERSION file"
  OUT="$(changelog_notes "$WANT")"
  [ -n "$OUT" ] || die "CHANGELOG.md has no '## [$WANT]' section with content"
  printf '%s\n' "$OUT"
  exit 0
fi

# --- preflight ---------------------------------------------------------------
# Each check below has cost a real release somewhere: a dirty tree ships uncommitted work under a
# tag that does not contain it, a tag that already exists silently no-ops, and notes written after
# the tag are notes nobody reads.
[ -f "$SELF/VERSION" ] || die "no VERSION file at $SELF"
VERSION="$(head -n1 "$SELF/VERSION" | tr -d '[:space:]')"
[ -n "$VERSION" ] || die "VERSION is empty"
echo "$VERSION" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+([-+].+)?$' || die "VERSION '$VERSION' is not semver"
TAG="v$VERSION"

[ -f "$SELF/CHANGELOG.md" ] || die "no CHANGELOG.md — the release notes come from it"

BRANCH="$(git -C "$SELF" rev-parse --abbrev-ref HEAD)"
[ "$BRANCH" = "main" ] || die "on branch '$BRANCH' — releases are cut from main"

[ -z "$(git -C "$SELF" status --porcelain)" ] || die "working tree is dirty — commit or stash first"

git -C "$SELF" rev-parse -q --verify "refs/tags/$TAG" >/dev/null && die "tag $TAG already exists locally"
if git -C "$SELF" ls-remote --exit-code --tags origin "$TAG" >/dev/null 2>&1; then
  die "tag $TAG already exists on origin"
fi

NOTES="$(changelog_notes "$VERSION")"
[ -n "$NOTES" ] || die "CHANGELOG.md has no '## [$VERSION]' section with content"

# Skipped only when the file is absent, which is the case in a fixture, never in a clone.
if [ -f "$SELF/tests/run.sh" ]; then
  step "running the test suite"
  bash "$SELF/tests/run.sh" >/dev/null || die "tests failed — not releasing"
else
  step "no tests/run.sh — skipping the suite"
fi
if [ -f "$SELF/core/gates/run-gates.sh" ]; then
  step "running the gates"
  bash "$SELF/core/gates/run-gates.sh" "$SELF" >/dev/null || die "gates failed — not releasing"
else
  step "no core/gates/run-gates.sh — skipping the gates"
fi

echo
echo "  version : $VERSION"
echo "  tag     : $TAG"
echo "  commit  : $(git -C "$SELF" rev-parse --short HEAD)"
echo
echo "--- release notes ---"
echo "$NOTES"
echo "---------------------"
echo

if [ "$DRY" -eq 1 ]; then
  step "dry run — no tag created, nothing pushed"
  exit 0
fi

# --- publish -----------------------------------------------------------------
step "tagging $TAG"
git -C "$SELF" tag -a "$TAG" -m "keel $VERSION"
step "pushing $TAG to origin"
git -C "$SELF" push origin "$TAG"

if command -v gh >/dev/null 2>&1; then
  step "creating the GitHub release"
  printf '%s\n' "$NOTES" | gh release create "$TAG" --title "keel $VERSION" --notes-file -
else
  step "gh not found — tag is pushed, create the release by hand with the notes above"
fi
step "released $TAG"
