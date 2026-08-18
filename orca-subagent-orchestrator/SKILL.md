---
name: orca-subagent-orchestrator
description: >-
  Run cost×benefit subagent orchestration ON Orca. Use this skill when the user wants Orca to
  actually spawn and supervise the subagents — create terminals/worktrees, launch codex/claude
  workers, track worker_done, coordinate a DAG, run decision gates — WHILE the decisions about
  how many agents, which roles, which tier/model/effort, and the cost/quota checks come from the
  subagent-orchestrator skill. Trigger it for "orchestrate this with Orca", "use Orca to run the
  subagents", "spawn a supervised agent team with cost control", "Orca orchestration but pick the
  cheapest capable models", or any request that pairs Orca supervised orchestration with model/cost
  selection. This is supervised orchestration (coordinator waits on worker_done / coordinates a DAG),
  NOT a full handoff — for "hand off / handover / give this to another agent" use orca-cli instead.
---

# Orca Subagent Orchestrator (cost brain + Orca hands)

Two layers, one job:

- **The brain (ours):** `skill://subagent-orchestrator` decides *whether* to use subagents, *how
  many*, *which roles*, *which tier → provider/model/effort*, the *cost mode*, the *escalation
  policy*, and *validation*. All cost definition and checking lives there — this skill never
  reinvents it.
- **The hands (Orca):** Orca orchestration *executes* that plan — creates terminals/worktrees,
  launches workers (`worker-start`), and manages progress (`check --wait`, `worker_done`, DAG
  deps, decision gates, `worker-release`).

This skill is the bridge that maps the plan onto Orca commands. Use it only for **supervised**
orchestration (coordinator waits on results / coordinates a DAG). For a full ownership handoff, use
`skill://orca-cli`.

## Prerequisites

- `skill://subagent-orchestrator` installed (the cost/decision source; this skill defers to it).
- Orca runtime ready and orchestration enabled (Settings → Experimental).
- Resolve the CLI once: `ORCA_CLI_COMMAND` if set, else `orca-dev` in a dev checkout, else
  **`orca-ide` on Linux** (never bare `orca` — it's the GNOME screen reader), else `orca`. Below,
  `ORCA` = the resolved executable.
- Confirm: `ORCA status --json` (running runtime). Load the version-matched surface before running
  commands: `ORCA skills get orchestration` — it is authoritative; don't guess flags from memory.

## Workflow

### 1. DECIDE — run the brain (ours)

Apply `skill://subagent-orchestrator` end to end to produce the **execution plan**: task scores,
criticality, one/many, agent count (minimum sufficient), and per-agent
`{ role, tier, provider, model, effort, deps }` + cost mode + validation + escalation. Do not
re-derive any of this here; this skill only *executes* the plan the brain produced.

### 2. COST CHECK — still the brain (ours)

- Run `skill://subagent-orchestrator/scripts/detect_providers.sh` to learn which agents are
  available/authenticated. In Orca, workers run as real provider CLIs, so usable providers are the
  detected ones (`claude`, `codex`; `omp`/`pi`/others if Orca lists them).
- Map each planned `tier → --agent/--model/--effort` per `references/orca-mapping.md`.
- **Live quota is `unknown`** (no local usage command). Be conservative: prefer medium tiers, and
  **reserve premium** for the highest-leverage worker (final review / adjudication), not early
  phases. Never fabricate quota numbers.

### 3. EXECUTE — Orca hands

Create the Run once, create every Task (encode the DAG with `--deps`), then start all *independent*
workers before waiting:

```bash
ORCA orchestration run-create --objective "<objective>" --json
ORCA orchestration task-create --spec "<role: task spec + success criteria>" --json
ORCA orchestration task-create --spec "<dependent task>" --deps '["<upstream_task_id>"]' --json
# One worker per planned agent; --model/--effort come straight from the plan:
ORCA orchestration worker-start --task <task_id> --worktree current --agent codex  --model <medium-id> --json
ORCA orchestration worker-start --task <task_id> --worktree current --agent claude --model sonnet --json
```

Placement: keep workers in the **active worktree** unless the plan requires isolation (concrete
file/checkout conflict, or the user asked for a new worktree). `--effort` only when the agent/model
supports it and reasoning depth warrants it. Full arg mapping: `references/orca-mapping.md`.

### 4. SUPERVISE — Orca hands

```bash
ORCA orchestration check --wait --types worker_done,escalation,question --timeout-ms 900000 --json
```

Process every message in the Delivery: reply to `question` (`orchestration reply --id <id> --body
<answer>`), open a `gate-create` for coordinator-owned DAG decisions, and after each settled
`worker_done` either reuse the exact terminal for the next Task or `worker-release --dispatch <id>`.
A timeout / `{count:0}` is a checkpoint, not a failure — keep rolling `check --wait`. Never release a
worker on timeout/heartbeat/idle.

### 5. ESCALATE — brain decides, Orca retries

On `--outcome failed` or an `escalation`: re-run the brain's escalation policy
(`skill://subagent-orchestrator/references/routing.md` §escalation) to pick the next tier — **never
silently retry the same model**. Fold the prior error + failure reason into the new task spec, then:

```bash
ORCA orchestration worker-start --task <task_id> --retry-of <failed_dispatch_id> \
  --worktree current --agent claude --model opus --effort high --json
```

Escalate on validation/test failure, material disagreement, low confidence, security risk, or
repeated lower-tier failure — not merely to gild a passing result.

### 6. VALIDATE & TERMINATE — brain criteria

Validate each result against its success criteria (`skill://subagent-orchestrator/references/contracts.md`).
For high-criticality tasks, dispatch a **final-reviewer** worker (premium) as its own Task, and
resolve conflicts with a single targeted adjudicator worker rather than rerunning everyone. Stop when
`requirements satisfied + validation passed + confidence acceptable` — don't spawn agents to nudge
confidence.

## Guardrails

- **Supervised only.** If the request is a full handoff ("hand off / handover / give this to another
  agent / another worktree"), this skill does not apply — use `skill://orca-cli`. Don't create
  `task-create` / `dispatch --inject` / `check --wait` for a handoff.
- **Cost truth is single-source.** Every "how many / which model / how much" answer comes from
  `skill://subagent-orchestrator`. This skill adds only the Orca execution mapping.
- Cleanup: `worker-release` after every settled worker unless the user asked to keep it.
- Never bare `orca` on Linux; never fabricate quota; never store/print secrets.

## References

- `references/orca-mapping.md` — tier → `worker-start` args, execution-plan → Orca-command
  translation (worked example), DAG deps, escalation retry, decision gates, quota reality in Orca.
- `skill://subagent-orchestrator` — the cost/decision brain (analysis, criticality, roles→tier,
  count, escalation, validation, cost modes, `detect_providers.sh`).
- `ORCA skills get orchestration` — authoritative, version-matched Orca command surface.
