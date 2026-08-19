---
type: design-note
title: Parallel activation policy
description: Why dispatch-parallel almost never fired even though the partition gate worked, and the three prose changes that moved the default from serial to parallel
---

# Design note: what actually blocked parallel execution

keel has had `dispatch-parallel` since [execution mode routing](execution-mode-routing.md): a
partition gate that groups tasks whose declared `[scope: …]` globs cannot touch the same file,
plus worktree isolation per implementer. The machinery works and the gate is conservative by
construction. It still almost never ran.

## The finding: the gate was fine, the trigger was not

`validate-parallel-scope.mjs` expresses a **relational** safety rule — *these writes are safe
because the paths differ*. That is strictly more than a unary per-call classifier can say, and it
is the part that is hard to build. It was never the bottleneck.

The bottleneck was that reaching `dispatch-parallel` required six conditions to hold at once:

1. `plan-writer` picked the slice axis rather than the layer axis;
2. `tasks-writer` mirrored that axis faithfully into tasks;
3. every task carried a `[scope: …]`;
4. the scopes survived pairwise-disjointness under the literal-prefix rule;
5. there were **≥3** of them;
6. the orchestrator chose the mode — against the skill's own closing line, *"When in doubt on a
   borderline count, prefer inline."*

Six serial doors, the last one a thumb on the scale for serial. Conditions 1-4 are real safety
work and stay. Conditions 5 and 6 were arbitrary, and this note removes them.

## The three changes

**The threshold drops from 3 to 2.** Two disjoint tasks are already a 2× speedup; the 3 excluded
the most common shape a small feature has. Nothing downstream depended on the number —
`KEEL_PARALLEL_MAX` already caps a batch at 4, so the ceiling was never the missing guard.

**The default inverts.** A partition that reports a batch larger than one now means take it. The
disjointness is *proven*, not assumed, so serial execution of a provably-disjoint batch is the
choice that needs justifying, and the skill asks for the reason out loud. The decision rule
collapses to one sentence: **a task waits only when it consumes the output of the one before
it.** Coupling sends work back to serial; task count does not.

**The mode becomes a property of the batch, not of the feature.** `implement-and-evaluate` used
to say *choose the execution mode ONCE, before the loop* — which threw away the partition's own
answer. The partition emits structure (`[T1,T3,T4][T2,T5][T6]`), and collapsing that into a
single mode for the whole loop means a feature whose early tasks are coupled and whose later ones
are disjoint can never upgrade. Re-partitioning at the top of each iteration fixes it: tasks
checked off leave the calculation and the rest regroup.

## Why a line in CLAUDE.md and not only in the skill

The likeliest reason the old rule rarely fired is that nobody read it. It lived in
`implement-and-evaluate/SKILL.md`, which enters context only when that skill is invoked — and the
decision it governs is made *before* invoking anything. A rule that must hold every turn has to be
loaded every turn, so the policy also lands as one paragraph in `CLAUDE.md.tmpl`, which is
resident from turn one. The cost is a handful of tokens per session.

It goes in the template's **static body**, not in a `<!-- BEGIN:keel:… -->` marker block. Marker
blocks exist to carry project-learned and pack-contributed content across `bootstrap.sh --force`
without being overwritten. This rule is keel's, not the project's: freezing it in a marker block
would pin every already-installed project to the version of the policy it was bootstrapped with,
which is the opposite of what a corrected default needs. See
[living project docs](living-project-docs.md) for the split.

## What this does not touch

The gate, the partition algorithm, worktree isolation, and the merge-back protocol are unchanged
— no new code, no new gate. Also unchanged: the four upstream conditions. A plan decomposed by
layer still produces tasks that overlap, and no activation policy can parallelize those; that is
`plan-writer`'s decomposition axis doing its job, and it is where the next round of this work
belongs.

Two known gaps stay open and are deliberately out of scope here: there is no progress channel
from a running implementer back to the controller (a partial finding surfaces only in the final
report), and an out-of-scope write is sent back to the implementer without `tasks.md` being
corrected, so the same bad scope is handed out again on a retry.

## Related

- [Execution mode routing](execution-mode-routing.md) — the three modes and the partition +
  worktree mechanism this policy triggers
- [Parallel work visibility](parallel-work-visibility.md) — how in-flight parallel work is
  rendered while it runs
- [Living project docs](living-project-docs.md) — why keel-owned rules live in the template body
  and project-owned ones in marker blocks
