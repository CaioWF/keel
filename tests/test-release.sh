# scripts/release.sh — the tag comes from VERSION and the notes come from CHANGELOG.md, so the
# two cannot drift. See docs/design-notes/packaging-and-release.md.
R="$HERE/../scripts/release.sh"
assert_file "$R" "release script exists"
[ -x "$R" ] && pass "release script is executable" || fail "release script is executable"
assert_file "$HERE/../CHANGELOG.md" "CHANGELOG.md exists"
assert_contains "$HERE/../CHANGELOG.md" "## [Unreleased]" "changelog keeps an Unreleased section"
assert_contains "$HERE/../CHANGELOG.md" "## [$(head -n1 "$HERE/../VERSION" | tr -d '[:space:]')]" "changelog has a section for the current VERSION"

# notes: one version's section, nothing from the next one.
N="$(new_sandbox)"
bash "$R" notes 0.2.0 > "$N/n.txt" 2>&1
assert_eq "0" "$?" "notes exits 0 for a known version"
assert_contains "$N/n.txt" "### Added" "notes carry the section body"
grep -qF "## [0.1.0]" "$N/n.txt" && fail "notes stop before the next version heading" || pass "notes stop before the next version heading"
grep -qF "## [0.2.0]" "$N/n.txt" && fail "notes exclude their own heading" || pass "notes exclude their own heading"

bash "$R" notes 9.9.9 > "$N/missing.txt" 2>&1
assert_eq "1" "$?" "notes fails when the version has no section"
assert_contains "$N/missing.txt" "no '## [9.9.9]' section" "the failure names the missing heading"

bash "$R" --nonsense > "$N/bad.txt" 2>&1
assert_eq "2" "$?" "an unknown flag is rejected"

# Preflight refuses to release from anywhere but a clean main. This repo is on a feature branch
# while the feature is being built, so assert the guard fires rather than that a release happens.
bash "$R" --dry-run > "$N/pre.txt" 2>&1
PRE=$?
if grep -qE "releases are cut from main|working tree is dirty|tag v.* already exists" "$N/pre.txt"; then
  assert_eq "1" "$PRE" "preflight blocks a release that would be wrong"
else
  assert_eq "0" "$PRE" "dry run passes preflight on a clean main"
  assert_contains "$N/pre.txt" "no tag created" "dry run changes nothing"
fi
