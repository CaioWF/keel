# Rolling pool (docs/design-notes/rolling-pool.md). The batch was a barrier: a task that finished
# early waited for its slowest sibling. These asserts pin the pool protocol and, above all, the
# no-reordering guarantee — a pool free to scan ahead would silently break plan order.
SK="$HERE/../core/claude/skills"
SDD="$SK/subagent-driven-development/SKILL.md"
NOTE="$HERE/../docs/design-notes/rolling-pool.md"

assert_contains "$SDD" "rolling pool, not as fixed batches" "the skill executes a pool, not batches"
assert_contains "$SDD" "validate-parallel-scope.mjs" "the skill calls the gate for the pool step"
assert_contains "$SDD" "The frontier is never skipped" "the skill states the no-reordering guarantee"
assert_contains "$SDD" "The pool removes waiting, not ordering" "the guarantee is stated as a rule, not an aside"
assert_contains "$SDD" "one more free slot" "a settled task frees a slot immediately"
assert_contains "$SDD" "Settle one task at a time" "merge-back and review are per task"

# implement-and-evaluate advertises what it delegates to.
assert_contains "$SK/implement-and-evaluate/SKILL.md" "rolling pool" "the mode table names the pool"

assert_file "$NOTE" "the rolling-pool design note exists"
assert_contains "$NOTE" "type: design-note" "the note is an OKF concept"
assert_contains "$NOTE" "no declared task dependencies" "the note says why the scheduler stays weak"
assert_contains "$HERE/../docs/design-notes/execution-mode-routing.md" "rolling-pool.md" "the routing note points at the pool"
