# Parallel feedback loop (docs/design-notes/parallel-feedback-loop.md). A dispatched
# implementer had no way to report a finding before its task ended, a proven-wrong scope
# survived the task that disproved it, and nothing capped dispatch depth.
SK="$HERE/../core/claude/skills"
SDD="$SK/subagent-driven-development/SKILL.md"
PROMPT="$SK/subagent-driven-development/implementer-prompt.md"
MECH="$SK/subagent-driven-development/references/dispatch-mechanics.md"
NOTE="$HERE/../docs/design-notes/parallel-feedback-loop.md"

# Mid-flight channel: one appended ledger line, reserved for premise-invalidating findings.
assert_contains "$PROMPT" "FINDING" "the implementer prompt defines the mid-flight finding line"
assert_contains "$PROMPT" "LEDGER_FILE" "the prompt carries a ledger placeholder to append to"
assert_contains "$PROMPT" "Append only" "findings are appended, never rewritten over a sibling"
assert_contains "$MECH" "Task N: FINDING" "dispatch-mechanics documents the finding format"
assert_contains "$SDD" "Read the ledger whenever a task settles" "the controller is obliged to read findings as tasks settle"

# The path has to be absolute: inside a worktree .git is a file and implementers never run git.
assert_contains "$PROMPT" "absolute" "the prompt says the ledger path is filled in absolute"
assert_contains "$SDD" "absolute" "the dispatch step passes the ledger absolute"

# A scope violation is corrupt partition data — tasks.md gets corrected and the batch regroups.
assert_contains "$SDD" "corrupt partition data" "an out-of-scope write is treated as bad partition input"
assert_contains "$SDD" "in \`tasks.md\`" "the correction lands in tasks.md, not only in the retry"
assert_contains "$SDD" "never re-dispatch it straight back into the pool" "a widened scope goes through next again before restarting"

# Depth cap: one generation deep, in the shape of the rule next to it.
assert_contains "$PROMPT" "Do not dispatch subagents of your own" "implementers do not fan out"
assert_contains "$SDD" "never dispatch subagents of their own" "the skill states the depth cap too"
assert_contains "$PROMPT" "BLOCKED report, not a fan-out" "a too-large task escalates instead of spawning"

# Rationale doc, reachable and registered.
assert_file "$NOTE" "the feedback-loop design note exists"
assert_contains "$NOTE" "type: design-note" "the note is an OKF concept"
assert_contains "$NOTE" "parallel-activation-policy.md" "the note links the activation policy it follows"
