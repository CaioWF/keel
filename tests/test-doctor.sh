# bootstrap.sh --doctor [--fix] — checks the LIVE installation, not the manifest --status reads.
# Every finding here is something that fails silently in a real project.
# See docs/design-notes/packaging-and-release.md.
D="$(new_sandbox)"
bash "$HERE/../bootstrap.sh" --dir "$D" >/dev/null 2>&1

bash "$HERE/../bootstrap.sh" --dir "$D" --doctor > "$D/clean.txt" 2>&1
assert_eq "0" "$?" "doctor exits 0 on a fresh install"
assert_contains "$D/clean.txt" "0 failure(s)" "a fresh install has no failures"

# A hook without its executable bit never fires — the most silent keel failure there is.
chmod -x "$D/.claude/hooks/phase-gate.mjs"
rm -f "$D/.specify/gates/validate-mermaid.mjs"
printf 'stale reason\n' > "$D/.specify/trivial"
touch -d '2 hours ago' "$D/.specify/trivial" 2>/dev/null || touch -t 200001010000 "$D/.specify/trivial"
printf '\n<!-- BEGIN:keel:orphan -->\nbody\n' >> "$D/CLAUDE.md"

bash "$HERE/../bootstrap.sh" --dir "$D" --doctor > "$D/broken.txt" 2>&1
assert_eq "1" "$?" "doctor exits 1 when something is broken"
assert_contains "$D/broken.txt" "not executable" "doctor catches a hook that lost its executable bit"
assert_contains "$D/broken.txt" "validate-mermaid.mjs" "doctor catches a gate missing from the install"
assert_contains "$D/broken.txt" "stale" "doctor catches a stale trivial marker"
assert_contains "$D/broken.txt" "orphan (1 BEGIN, 0 END)" "doctor catches an unterminated marker block"
assert_contains "$D/broken.txt" "re-run with --fix" "doctor points at the repair it can perform"

bash "$HERE/../bootstrap.sh" --dir "$D" --doctor --fix > "$D/fixed.txt" 2>&1
assert_contains "$D/fixed.txt" "re-checking" "--fix re-checks after repairing"
[ -x "$D/.claude/hooks/phase-gate.mjs" ] && pass "--fix restores the hook's executable bit" || fail "--fix restores the hook's executable bit"
assert_file "$D/.specify/gates/validate-mermaid.mjs" "--fix restores the missing gate from the source clone"
assert_nofile "$D/.specify/trivial" "--fix removes the stale trivial marker"
# A corrupt marker block is deliberately not auto-fixed: that content is the project's, not keel's.
assert_contains "$D/fixed.txt" "repair by hand" "a malformed marker block is left for a human"

# A manifest that disagrees with the disk is a failure in the direction that means a half-install.
node -e 'const f=process.argv[1],fs=require("fs");const m=JSON.parse(fs.readFileSync(f));m.packs=["saas-security"];fs.writeFileSync(f,JSON.stringify(m,null,2))' "$D/.specify/keel.json"
bash "$HERE/../bootstrap.sh" --dir "$D" --doctor > "$D/packs.txt" 2>&1
assert_contains "$D/packs.txt" "recorded but not installed: saas-security" "doctor catches a pack in the manifest that is not on disk"

# Not installed at all: the doctor says so instead of crashing.
E="$(new_sandbox)"
bash "$HERE/../bootstrap.sh" --dir "$E" --doctor > "$E/none.txt" 2>&1
assert_eq "1" "$?" "doctor exits 1 on a directory with no keel"
assert_contains "$E/none.txt" "not installed here" "doctor names the missing manifest"

# --fix is meaningless outside --doctor, and bootstrap must not silently install instead.
bash "$HERE/../bootstrap.sh" --dir "$E" --fix > "$E/badflag.txt" 2>&1
assert_eq "2" "$?" "--fix without --doctor is rejected"
assert_nofile "$E/CLAUDE.md" "the rejected run installed nothing"
