---
type: design-note
title: Parallel feedback loop
description: The three channels a dispatched implementer was missing — mid-flight findings, scope correction back into tasks.md, and a depth cap — and why none of them needed new machinery
---

# Design note: what a dispatched implementer could not tell anybody

[Parallel activation policy](parallel-activation-policy.md) fixed when concurrent work
starts. This note is about what happens while it runs. Three channels were missing, and
each failure is silent — the run looks healthy and produces the wrong thing.

## A finding could not travel until the task ended

An implementer writes exactly one artifact, its report, and it writes it at the end. If it
discovers on its second file that the interface the plan promised does not exist, three
siblings keep building against that interface for as long as the task takes. The controller
learns when everything has already been built wrong.

The ledger already existed for a different reason: `.git/sdd/<feature>/progress.md` is the
recovery map that survives compaction, appended by the controller when a task's review comes
back clean. It is a file, appends are cheap, and `keel-watch` already tails it. So the
channel is one more kind of line in it, written by the implementer rather than the
controller:

```
Task N: FINDING — <what is wrong, and whose work it affects>
```

Append-only and one line, because siblings append concurrently. Reserved for a finding that
invalidates someone else's premise — ordinary progress stays in the report, or the ledger
becomes a log nobody reads. The controller's obligation is the other half: read the ledger
between batches, not only when resuming after compaction.

This needs the path to be passed **absolute**. Inside a worktree `.git` is a file rather
than a directory, and implementers never run git, so the relative path the controller uses
resolves for the controller and nowhere else. That is why `[LEDGER_FILE]` is a filled
placeholder in the prompt template instead of a convention the implementer derives.

## A wrong scope survived the task that proved it wrong

`validate-parallel-scope.mjs check` catches an implementer that wrote outside its declared
`[scope: …]`, and the skill said to send the task back. Nothing updated `tasks.md`. The
scope that had just been demonstrated wrong stayed in the file, so the retry got the same
constraint and the next partition kept trusting it.

A scope violation is corrupt partition data, not just a failed task. The fix is to decide
which side was wrong before re-dispatching — widen the scope in `tasks.md` if the work
genuinely needs those files, or keep it and tell the implementer the files are out of bounds
— and then **re-run the partition**, because a widened scope may no longer be disjoint from
a sibling's and the batch has to regroup before anything goes back out.

## Nothing stopped a second generation

`maxDepth` is standard in agent runtimes; keel had no equivalent. An implementer could invoke
`dispatching-parallel-agents` and open a fan-out inside its own worktree — files nobody
tracks, in a tree the controller merges back wholesale, reporting to a parent that vanishes
when the task ends. The cap takes the shape of the rule that already works next to it
(*implementers never run git*): implementers never dispatch subagents. One generation deep,
always. A task too large to do alone is a BLOCKED report, not a fan-out.

## Why no code

All three are prose, in the prompt template and the skill that fills it. The ledger file,
the scope checker, and the worktree isolation all already exist; what was missing was the
obligation to use them at the right moment. A hook could not enforce the depth cap anyway —
the dispatch happens inside a subagent's own turn, where the controller's rules are the only
thing present.

What is still missing: nothing reacts to a `FINDING` automatically. The controller reads it
between batches, which bounds the damage to one batch rather than to the whole feature, but
an in-flight sibling built on the invalidated premise keeps going until it finishes.
Interrupting a running implementer is a real capability gap, and it belongs with the rolling
pool work, where a task settling early is already the trigger the scheduler watches.

## Related

- [Parallel activation policy](parallel-activation-policy.md) — when a batch runs
  concurrently in the first place
- [Execution mode routing](execution-mode-routing.md) — the modes, the partition, and the
  worktree mechanism
- [Parallel work visibility](parallel-work-visibility.md) — `keel-watch` renders the ledger
  tail this note now writes to
