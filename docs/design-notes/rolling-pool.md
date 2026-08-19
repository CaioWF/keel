---
type: design-note
title: Rolling pool
description: Why the fixed batch was a barrier that made fast tasks wait for slow siblings, and how the next mode fills slots without reordering work
---

# Design note: the batch was a barrier

[Parallel activation policy](parallel-activation-policy.md) fixed when concurrent work starts.
[Parallel feedback loop](parallel-feedback-loop.md) fixed what a running implementer can say.
This one is about the shape of the concurrency itself.

`dispatch-parallel` ran fixed batches: partition the unchecked tasks into groups of
pairwise-disjoint scopes, dispatch a whole group, wait for all of it, merge it back, review it,
then compute the next group. Every step of that is a barrier. A task that finishes in two minutes
holds a worktree and an idle slot until its slowest sibling finishes in twenty. With a cap of four,
a batch runs at the speed of its worst member, three times over.

## The frontier, not the queue

The fix is a rolling pool: when one task settles, start the next eligible one immediately. The
risk in any pool is reordering — if the scheduler is free to scan ahead for something that fits,
it will eventually start Task 9 before Task 3, and the plan's implicit ordering (Task N reads what
Task N-1 wrote) breaks with no error anywhere.

So `next` never scans ahead. It offers exactly one candidate: the **frontier**, the first task that
is neither checked off nor in flight. The frontier starts if its scope is disjoint from every
in-flight scope and the pool has room; otherwise the answer is `WAIT` and nothing else is
considered. File order still governs what starts. The pool removes waiting, not ordering.

That is a deliberately weaker scheduler than a work-stealing one, and it is the version that is
safe without a dependency graph. keel has no declared task dependencies — `[scope: …]` says what a
task writes, not what it reads. Reordering on the strength of write-disjointness alone would be a
guess about reads, and the whole partition design is built on refusing that kind of guess.

## What the controller asks

```
validate-parallel-scope.mjs next specs/<feature>/tasks.md --in-flight "Task 1, Task 3"
```

In-flight tasks are named by label, not by glob: the gate reads their scopes out of `tasks.md`
itself, so the controller cannot paste a stale scope. Answers are `START: Task N — …`, `WAIT: Task
N — <reason>` (overlap, pool full, broad scope needing an empty pool), or `POOL: empty|draining`.
Dispatch each `START` and ask again until the answer is `WAIT`.

A label the gate cannot find, or one that is already checked off, exits 1 rather than being
ignored. The caller's view of the pool disagreeing with `tasks.md` is exactly the state where
guessing double-dispatches a task, and a double dispatch of two implementers into the same scope is
the clobber the whole design exists to prevent.

## Review survives, and gets sharper

The tree-snapshot model needed no change. Merge-backs are serialized by the controller even when
implementation is concurrent, so each task gets `BASE` → merge its worktree → `HEAD`, and
`git diff BASE HEAD -- <that task's scope>` is exactly that task's work. `HEAD` becomes the next
`BASE`. Under batches the same diff had to be sliced back out of a combined `BATCH_BASE..BATCH_HEAD`
range; per-task snapshots are the narrower, more obvious version of it.

## Known limits

The worktree is created by the harness, not by keel, so keel does not control what commit it
branches from. Uncommitted work already merged into the main tree may not be visible inside a
worktree started afterwards. This is not new — a second batch had the same exposure — and it is why
a task that *reads* an earlier task's output should be coupled in the plan rather than left to the
scheduler.

Nothing interrupts a task that is already running. A `FINDING` that invalidates an in-flight
sibling's premise still lets that sibling run to completion; the pool only affects what has not
started yet. Interruption needs a channel into a live subagent, which the harness does not expose
today.

## Related

- [Parallel activation policy](parallel-activation-policy.md) — when a batch of disjoint tasks is
  taken at all
- [Parallel feedback loop](parallel-feedback-loop.md) — the ledger `FINDING` line the controller
  reads as each task settles
- [Execution mode routing](execution-mode-routing.md) — the modes, the partition, and the worktree
  mechanism the pool schedules
