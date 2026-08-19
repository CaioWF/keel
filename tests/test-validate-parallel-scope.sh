V="$HERE/../core/gates/validate-parallel-scope.mjs"

assert_file "$V" "validate-parallel-scope gate exists"

# partition: disjoint Task 1 + Task 2 batch together; overlapping Task 3 splits; broad Task 4 solo
S1="$(new_sandbox)"
cat > "$S1/tasks.md" <<'EOF'
# Tasks
## Implementation Checklist
- [ ] Task 1: module a (AC-1) [scope: src/a/**, tests/a/**]
- [ ] Task 2: module b (AC-2) [scope: src/b/**, tests/b/**]
- [ ] Task 3: touches a/x (AC-3) [scope: src/a/x.ts]
- [ ] Task 4: cross-cutting, no scope
EOF
node "$V" partition "$S1/tasks.md" > "$S1/out.txt" 2>&1
assert_eq "0" "$?" "partition exits 0 on valid tasks.md"
assert_contains "$S1/out.txt" "parallel ×2" "disjoint Task 1 + Task 2 batch in parallel"
assert_contains "$S1/out.txt" "Batch 1 (parallel ×2): Task 1, Task 2" "batch 1 groups the two disjoint tasks"
assert_contains "$S1/out.txt" "Task 4: (no scope)" "no-scope task reported solo"
rm -rf "$S1"

# partition: all scopes overlap -> no parallel batch
S2="$(new_sandbox)"
cat > "$S2/tasks.md" <<'EOF'
- [ ] Task 1: a (AC-1) [scope: src/core/**]
- [ ] Task 2: a2 (AC-2) [scope: src/core/util.ts]
EOF
node "$V" partition "$S2/tasks.md" > "$S2/out.txt" 2>&1
assert_contains "$S2/out.txt" "No batch >1" "overlapping scopes yield no parallel batch"
rm -rf "$S2"

# partition: malformed scope (missing ]) -> exit 1
S3="$(new_sandbox)"
printf -- '- [ ] Task 1: x (AC-1) [scope: src/a/**\n' > "$S3/tasks.md"
node "$V" partition "$S3/tasks.md" >/dev/null 2>&1; rc=$?
[ "$rc" -eq 1 ] && pass "malformed scope fails (exit 1)" || fail "malformed scope should exit 1 (got $rc)"
rm -rf "$S3"

# check: files inside declared scope -> exit 0
node "$V" check "src/a/**, tests/a/**" src/a/x.ts tests/a/y.test.ts >/dev/null 2>&1
assert_eq "0" "$?" "in-scope files pass check"

# check: a file outside declared scope -> exit 1
node "$V" check "src/a/**" src/a/x.ts src/b/leak.ts >/dev/null 2>&1; rc=$?
[ "$rc" -eq 1 ] && pass "out-of-scope file fails check (exit 1)" || fail "out-of-scope file should exit 1 (got $rc)"

# check: ./-prefixed changed path normalizes and matches
node "$V" check "src/a/**" ./src/a/x.ts >/dev/null 2>&1
assert_eq "0" "$?" "leading ./ normalized in check"

# next: the rolling-pool step. Names the ONE task that may start given what is in flight,
# never skipping the frontier — the pool removes waiting, not ordering.
# See docs/design-notes/rolling-pool.md.
S3="$(new_sandbox)"
cat > "$S3/tasks.md" <<'EOF'
# Tasks
- [x] Task 1: already done [scope: src/a/**]
- [ ] Task 2: module b [scope: src/b/**]
- [ ] Task 3: module c [scope: src/c/**]
- [ ] Task 4: inside b [scope: src/b/deep/**]
- [ ] Task 5: cross-cutting, no scope
EOF
node "$V" next "$S3/tasks.md" > "$S3/o1.txt" 2>&1
assert_eq "0" "$?" "next exits 0 on an empty pool"
assert_contains "$S3/o1.txt" "START: Task 2" "next skips the checked-off task and starts the frontier"

node "$V" next "$S3/tasks.md" --in-flight "Task 2" > "$S3/o2.txt" 2>&1
assert_contains "$S3/o2.txt" "START: Task 3" "a disjoint frontier starts while a sibling runs"

node "$V" next "$S3/tasks.md" --in-flight "Task 2, Task 3" > "$S3/o3.txt" 2>&1
assert_contains "$S3/o3.txt" "WAIT: Task 4" "an overlapping frontier waits instead of being skipped"
assert_contains "$S3/o3.txt" "overlaps Task 2" "the wait names which in-flight task it collides with"

node "$V" next "$S3/tasks.md" --in-flight "Task 2, Task 3, Task 4" > "$S3/o4.txt" 2>&1
assert_contains "$S3/o4.txt" "WAIT: Task 5" "a broad-scope task waits for an empty pool"

KEEL_PARALLEL_MAX=2 node "$V" next "$S3/tasks.md" --in-flight "Task 2, Task 3" > "$S3/o5.txt" 2>&1
assert_contains "$S3/o5.txt" "pool full" "the pool cap is honored"

# The caller's view of the pool disagreeing with tasks.md is an error, not a guess.
node "$V" next "$S3/tasks.md" --in-flight "Task 9" > "$S3/o6.txt" 2>&1
assert_eq "1" "$?" "an unknown in-flight label fails (exit 1)"
node "$V" next "$S3/tasks.md" --in-flight "Task 1" > "$S3/o7.txt" 2>&1
assert_eq "1" "$?" "an in-flight label already checked off fails (exit 1)"

cat > "$S3/all-done.md" <<'EOF'
- [x] Task 1: done [scope: src/a/**]
EOF
node "$V" next "$S3/all-done.md" > "$S3/o8.txt" 2>&1
assert_contains "$S3/o8.txt" "POOL: empty" "next reports an exhausted checklist"
rm -rf "$S3"
