# Plan → Orca mapping

How the subagent-orchestrator execution plan becomes Orca orchestration commands. `ORCA` = the
resolved CLI (`orca-ide` on Linux). Load `ORCA skills get orchestration` for the authoritative flag
list; this file only maps *our* decisions onto it.

## Contents
- Tier → worker-start args
- Execution-plan → commands (worked example)
- DAG dependencies
- Escalation retry
- Decision gates
- Quota reality in Orca

## Tier → `worker-start` args

The brain assigns a tier + provider per role; translate to `--agent` / `--model` / `--effort`:

| Our tier | `--agent claude` `--model` | `--agent codex` `--model` | `--effort` |
|---|---|---|---|
| premium | opus     | (premium codex id)  | high / xhigh (if reasoning_depth ≥ 70 and supported) |
| medium  | sonnet   | (medium codex id)   | medium / omit |
| cheap   | haiku    | (cheap codex id)    | omit |

Rules:
- `--effort` **requires** `--model` and applies only to a fresh agent terminal; it cannot combine
  with `--terminal`. Use it only when the agent/model advertises the level and the plan's
  `reasoning_depth` justifies it.
- Codex model ids are environment-specific — discover the real ids (Codex config) and map them to
  premium/medium/cheap. Never route on an unconfirmed id.
- Orca may expose other agents (`opencode`, `gemini`, `droid`, `grok`, `cursor`, `omp`, `pi`). Use
  them only if the brain's provider-diversity decision calls for them and they're detected.
- Placement `--worktree`: `current` (default — same worktree, fresh agent session), an exact
  existing worktree id, `new-child` (stacked/dependent), or `new-top-level` (independent). Only
  create a new worktree when the plan requires isolation.

## Execution-plan → commands (worked example)

Given this plan from the brain (parallel experts → integrate → premium review, mode=balanced):

```yaml
agents:
  - { id: architecture, role: architect,         tier: premium, provider: claude, model: opus,   effort: high }
  - { id: security,     role: security-reviewer, tier: premium, provider: codex,  model: <prem>  }
  - { id: impl,         role: implementer,        tier: medium,  provider: codex,  model: <med>, deps: [architecture] }
  - { id: review,       role: final-reviewer,     tier: premium, provider: claude, model: opus,   deps: [impl, security] }
```

Becomes:

```bash
ORCA orchestration run-create --objective "Design + implement X" --json
# tasks (capture task ids from --json):
A=$(ORCA orchestration task-create --spec "architect: ... success: ..." --json)          # architecture
S=$(ORCA orchestration task-create --spec "security-reviewer: ... success: ..." --json)  # security
I=$(ORCA orchestration task-create --spec "implementer: ... success: ..." --deps '["<A_id>"]' --json)
R=$(ORCA orchestration task-create --spec "final-reviewer: ... success: ..." --deps '["<I_id>","<S_id>"]' --json)
# start independent workers first (architecture + security have no deps):
ORCA orchestration worker-start --task <A_id> --worktree current --agent claude --model opus --effort high --json
ORCA orchestration worker-start --task <S_id> --worktree current --agent codex  --model <prem>          --json
# supervise; as deps clear, task-list --ready surfaces I then R:
ORCA orchestration check --wait --types worker_done,escalation,question --timeout-ms 900000 --json
# when <A_id> completes and I is ready:
ORCA orchestration worker-start --task <I_id> --worktree current --agent codex --model <med> --json
# after impl + security settle, dispatch the premium final review:
ORCA orchestration worker-start --task <R_id> --worktree current --agent claude --model opus --json
# release each settled worker unless reused:
ORCA orchestration worker-release --dispatch <dispatch_id> --json
```

`task-list --ready --json` is the coordinator's external memory for what's dispatchable now. Keep the
DAG shallow (≤3–4 levels) per the brain's parallelization guidance.

## DAG dependencies

Encode the brain's dependency graph with `task-create --deps '["<id>", ...]'`. A task stays
`pending`/`blocked` until its deps complete, then becomes `ready`. Dispatch each independent wave
together; only start a dependent worker once `task-list --ready` shows it.

## Escalation retry

The brain (`skill://subagent-orchestrator/references/routing.md` §escalation) chooses the next tier
after a failure. Execute it as a retry that carries provenance:

```bash
ORCA orchestration worker-start --task <task_id> --retry-of <failed_dispatch_id> \
  --worktree current --agent claude --model opus --effort high --json
```

Put the prior error + failure reason + hypotheses into the task spec (update via
`task-update --id <task_id> --result ...` or a fresh spec). After 3 consecutive failures Orca
circuit-breaks the task to `failed` — surface that to the brain rather than looping.

## Decision gates

For coordinator-owned DAG decisions (which branch to take, accept/reject an architecture), use gates
— not a worker `ask`:

```bash
ORCA orchestration gate-create --task <task_id> --question "Adopt design A or B?" --options '["A","B"]' --json
ORCA orchestration gate-resolve --id <gate_id> --resolution "A" --json
```

A worker's blocking question comes in as a `question` message → answer with `orchestration reply`.

## Quota reality in Orca

Orca workers consume the real provider's quota (each `--agent claude`/`--agent codex` worker is a
real CLI session). Live quota is still `unknown` locally, so:

- Prefer medium-tier workers; **reserve premium** for the single highest-leverage worker
  (final-reviewer / adjudicator), per the brain's cost mode.
- In `economy`/emergency mode: fewer parallel premium workers, more sequential escalation.
- Don't spin extra parallel premium workers just because worktrees are cheap to create — the AI cost,
  not the worktree, is the constraint.
