# Parallel activation policy (docs/design-notes/parallel-activation-policy.md). The partition
# gate always worked; what blocked dispatch-parallel was the activation prose. These asserts
# pin the corrected default so an edit cannot quietly restore the serial bias.
SK="$HERE/../core/claude/skills"
IE="$SK/implement-and-evaluate/SKILL.md"
SDD="$SK/subagent-driven-development/SKILL.md"
C="$HERE/../core/claude/CLAUDE.md.tmpl"
NOTE="$HERE/../docs/design-notes/parallel-activation-policy.md"

# Threshold: two disjoint tasks are enough. The old rule needed three.
assert_contains "$IE" "≥2 tasks with declared, **pairwise-disjoint**" "mode table triggers dispatch-parallel at 2 tasks"
assert_contains "$SDD" "2+ tasks whose declared" "subagent-driven-development states the same threshold"
grep -qF "≥3" "$IE" && fail "implement-and-evaluate still carries the ≥3 threshold" || pass "the ≥3 threshold is gone from the mode table"

# Default: parallel when proven disjoint, and serial owes a reason.
assert_contains "$IE" "a task waits only when it consumes the output of the one before it" "the one-sentence decision rule is stated"
assert_contains "$IE" "a batch larger than one ⇒ take \`dispatch-parallel\`" "a proven-disjoint batch is taken, not weighed"
grep -qF "prefer inline" "$IE" && fail "the 'when in doubt, prefer inline' thumb on the scale is back" || pass "no prose tilts a borderline batch toward inline"

# Mode is a property of the batch: re-partition at the top of every iteration.
assert_contains "$IE" "The mode is a property of the **batch**" "mode is scoped to the batch, not the feature"
assert_contains "$IE" "Re-partition after every batch" "implement-and-evaluate re-decides per batch"
assert_contains "$IE" "The partition runs at the top of EVERY iteration" "the loop step itself repeats the partition"
assert_contains "$SDD" "one more free slot" "subagent-driven-development re-asks what may start as slots free up"

# The rule has to be resident every turn, not only when the skill is invoked.
assert_contains "$C" "Parallel is the default whenever the partition proves it" "CLAUDE.md carries the policy from turn one"
assert_contains "$C" "per batch" "CLAUDE.md says the mode is picked per batch"

# Rationale doc exists and is reachable from both homes of the rule.
assert_file "$NOTE" "the activation-policy design note exists"
assert_contains "$NOTE" "type: design-note" "the note is an OKF concept"
assert_contains "$IE" "parallel-activation-policy.md" "implement-and-evaluate cites the rationale"
assert_contains "$HERE/../docs/design-notes/execution-mode-routing.md" "parallel-activation-policy.md" "the routing note points at the policy that supersedes its threshold"
