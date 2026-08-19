---
name: implement-and-evaluate
description: Orchestrates the implement-feature, evaluator, fix-runner loop for the active feature until all Acceptance Criteria are met and quality gates are green.
---

# implement-and-evaluate

When: analyze has reported clean and spec.md + plan.md both carry `status: approved`; this is the main implementation loop for a feature, run task by task until `tasks.md` is fully checked off.

Template: none — this skill orchestrates other skills, it does not fill or produce a template-based artifact itself.

Output: a fully implemented, gate-green feature with every `tasks.md` checkbox ticked and every `spec.md` `Acceptance Criteria` scenario passing.

## Mode Selection

The mode is a property of the **batch**, not of the feature. Choose it before every batch, from the partition over the tasks still unchecked plus `plan.md` for coupling — see `docs/design-notes/parallel-activation-policy.md` for why it is re-decided rather than fixed once, and `docs/design-notes/execution-mode-routing.md` for the modes themselves.

| Signal | Mode | How each task runs |
|---|---|---|
| ≥2 tasks with declared, **pairwise-disjoint** `[scope: …]` (the partition reports a batch larger than one) | **dispatch-parallel** | delegate to `subagent-driven-development`, which runs the disjoint tasks concurrently as a rolling pool — each in its own worktree (`isolation: "worktree"`), merged back as it settles rather than at a batch barrier |
| ≥2 tasks, scopes overlap or undeclared | **dispatch** | delegate the whole task loop to `subagent-driven-development` — fresh implementer subagent per task, one at a time, tree snapshots, per-role model routing |
| 1 task left, **or** tightly-coupled (tasks share state / touch the same files) | **inline** | invoke `implement-feature` as a Skill (session model); `fix-runner` inline |

**The decision rule is one sentence: a task waits only when it consumes the output of the one before it.** Two disjoint tasks are already 2×, so there is no count below which parallelism stops paying.

`dispatch` and `dispatch-parallel` are the same skill (`subagent-driven-development`) — the difference is whether it fans out a batch of disjoint tasks or runs one implementer at a time.

**Always run the partition — it is the visible input to this decision, not an afterthought.** Before choosing the mode for a batch, run:

```
node .specify/gates/validate-parallel-scope.mjs partition specs/<active-feature>/tasks.md
```

Read the batches it computes and **announce the result in one line before each batch** — how many tasks remain, how the partition grouped them, and the mode you picked — e.g. `Batch: dispatch-parallel — 6 tasks left → [T1,T3,T4][T2,T5][T6]` or `Batch: inline — 1 task left`. This makes the mode decision auditable instead of silent; a partition that finds a real multi-task batch but gets run as plain `dispatch` or `inline` anyway is a missed parallelization the human can now catch. If the partition reports no batch larger than one task, say so (`no disjoint batch → dispatch`) — there is nothing to parallelize in this batch.

The partition output feeds the table: **a batch larger than one ⇒ take `dispatch-parallel`.** It is the default whenever the partition proves the scopes disjoint, and the proof is mechanical — `validate-parallel-scope` only groups tasks it can show cannot touch the same file. Running such a batch serially is a choice that needs a reason, so state the reason when you make it. No batch larger than one ⇒ choose between `dispatch` (≥2 tasks left) and `inline` (the last task, or tasks the plan shows are coupled).

Dispatch carries real overhead (tree snapshot, brief file, round-trip, re-integration); the parallel variant adds worktree setup + merge-back per batch. That overhead is per batch, not per task, and it is paid in wall-clock the batch runs concurrently anyway. Inline stays the right call for one remaining task, or when `plan.md` shows the tasks share state — coupling, not count, is what sends work back to serial.

**Re-partition after every batch.** Tasks checked off in the last batch drop out of the calculation, which regroups the rest: a feature whose early tasks are coupled and whose later ones are disjoint upgrades to `dispatch-parallel` mid-loop instead of running the whole loop in whatever mode the first batch happened to need.

Steps:
1. Resolve the active feature from `.specify/state` (fallback: newest dir under `specs/`).
2. Loop while `specs/<active-feature>/tasks.md` has unchecked top-level tasks:
   a. Run the partition (`validate-parallel-scope.mjs partition …`) over the tasks still unchecked, pick this batch's mode, announce it in one line per `## Mode Selection`, then execute the batch that way. The partition runs at the top of EVERY iteration — the tasks just checked off drop out and regroup the rest.
      - **inline** → invoke `implement-feature` for the next unchecked task (ONE task per iteration).
      - **dispatch** → hand the next unchecked task to `subagent-driven-development`, which owns the snapshot + brief + implementer dispatch + model routing for it; then resume this loop at step 2b with the task's result.
      - **dispatch-parallel** → hand the next unchecked **batch** (the disjoint-scope group from `validate-parallel-scope partition`) to `subagent-driven-development`, which owns the batch snapshot + per-task briefs + concurrent worktree-isolated implementer dispatch + merge-back for it; then resume this loop at step 2b, evaluating the ACs of every task in the batch.
   b. Invoke evaluator to score the relevant `Acceptance Criteria` against the new state.
   c. If evaluator reports any FAIL, invoke fix-runner, then re-invoke evaluator to confirm.
   d. Repeat b-c until evaluator reports all relevant scenarios PASS and gates are green, then proceed to the next task.
3. Stop the loop early and report the blocker if: the phase-gate blocks an edit (spec/plan not approved), a fix-runner attempt requires scope beyond the current task, or the same scenario fails three iterations in a row without progress.
4. Once all tasks are checked and a final fix-runner pass confirms `.specify/gates/run-gates.sh` is green, run evaluator once more over the full `Acceptance Criteria` list as a final confirmation before handing off. After that pass, `specs/<active-feature>/contract.md` should carry a PASS `status:` for every `AC-N` and for its `Full-Suite Check` — a criterion still `PENDING` there was never actually verified, whatever the checkboxes say.
5. Do not commit. Accumulate changes; commit happens later, once code-review and the human both sign off.

Next: review-and-simplify.
