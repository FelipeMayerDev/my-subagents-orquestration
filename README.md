# my-subagents-orquestration

This repo contains **two** cost×benefit orchestration skills for AI coding agents (Claude Code /
omp and compatible harnesses):

1. **`subagent-orchestrator`** — the decision brain. Turns a task into the *minimum* amount of AI
   work that produces a reliable result: decides **whether** subagents are needed, **how many**,
   **which roles**, and **which model/provider** (in-harness `task` tool, `claude`, `codex`) gives
   sufficient quality at the lowest cost and quota — escalating only when the expected gain justifies
   the cost.
2. **`orca-subagent-orchestrator`** — the Orca bridge. Executes that plan on
   [Orca](https://orca.computer) supervised orchestration: creates terminals/worktrees, launches
   `codex`/`claude` workers (`worker-start`), and tracks progress (`worker_done`, DAG deps, decision
   gates). All cost/model/count decisions still come from `subagent-orchestrator` — the bridge only
   maps the plan onto Orca commands.

> Use the cheapest model capable of the task with acceptable reliability. Add an agent only while
> `expected_gain > added_cost`. Escalate on failure, not on "could be better".

## What's inside

```
subagent-orchestrator/
├── SKILL.md                    # the orchestration loop (analyze → count → roles → tier → escalate → validate → terminate)
├── references/
│   ├── routing.md              # analysis dims, criticality bands, role→tier map, escalation, parallelization, diversity, cost modes, execution-plan schema
│   ├── contracts.md            # handoff contract, validation checklists, final-reviewer, conflict resolution, failure recovery, early termination
│   └── providers.md            # real provider detection, tier→model mapping, invocation recipes, quota reality, safety
└── scripts/
    └── detect_providers.sh     # deterministic availability/auth discovery (claude, codex, zai, in-harness task tool)

orca-subagent-orchestrator/     # depends on subagent-orchestrator (single source of cost truth)
├── SKILL.md                    # bridge: DECIDE (ours) → COST CHECK (ours) → EXECUTE/SUPERVISE (Orca)
└── references/
    └── orca-mapping.md         # tier → worker-start --agent/--model/--effort, plan → Orca commands, DAG deps, escalation retry, gates
```

## The Orca variant

`orca-subagent-orchestrator` is a **bridge**, not a fork: it reuses `subagent-orchestrator` for every
cost/role/model/count decision (via `skill://subagent-orchestrator`) and adds only the mapping onto
Orca orchestration primitives. Install **both** skills; the bridge depends on the brain.

Use it when you want Orca to actually spawn and **supervise** the agents (create terminals, run
`worker-start`, wait on `worker_done`, coordinate a DAG) while the cheapest-capable-model and
cost/quota logic stays in `subagent-orchestrator`. It requires the Orca runtime with the
orchestration experimental feature enabled, and resolves the CLI as `orca-ide` on Linux (never bare
`orca`). It is **supervised** orchestration only — for a full ownership handoff use Orca's `orca-cli`
skill instead.

## Install

Each skill is a self-contained directory. Install `subagent-orchestrator/` for cost×benefit
decisions; add `orca-subagent-orchestrator/` too if you want Orca to run the workers (it depends on
`subagent-orchestrator`, so never install it alone).

### Option A — manual copy (works everywhere)

Clone, then copy into your skills directory:

```bash
git clone https://github.com/FelipeMayerDev/my-subagents-orquestration.git
```

Then copy the skill directory (or both) into whichever of these your agent uses:

| Agent / harness | Skills directory |
|---|---|
| omp            | `~/.omp/agent/skills/` |
| Claude Code    | `~/.claude/skills/`    |
| Project-local  | `<repo>/.claude/skills/` or `<repo>/.agents/skills/` |

Example (omp) — install both:

```bash
cp -r my-subagents-orquestration/subagent-orchestrator      ~/.omp/agent/skills/
cp -r my-subagents-orquestration/orca-subagent-orchestrator ~/.omp/agent/skills/
```

Restart your agent session (skills are registered at session start). The skill then triggers on
prompts like "orchestrate this", "use subagents", "parallelize this", "which model should do X",
or any decision between one agent and many.

### Option B — skills CLI

If you use the [skills](https://skills.sh) package manager:

```bash
npx skills add FelipeMayerDev/my-subagents-orquestration@subagent-orchestrator -g -y
npx skills add FelipeMayerDev/my-subagents-orquestration@orca-subagent-orchestrator -g -y
```

## Verify

Run the detection script — its output is a live self-check of what's available in your environment:

```bash
bash subagent-orchestrator/scripts/detect_providers.sh
```

Expected shape:

```yaml
providers:
  claude:  { available: true,  authenticated: true, models: [opus, sonnet, haiku] }
  codex:   { available: true,  authenticated: true }
  zai:     { available: false }          # no first-class CLI; only if a GLM endpoint is configured
  omp_task_tool: { available: true }     # primary path — no external quota
```

## Notes & scope

- **Live quota is reported as `unknown`.** No local CLI (`claude`, `codex`) exposes real usage; the
  skill degrades honestly instead of inventing numbers. It prefers the in-harness `task` tool
  (no external quota) and uses `claude -p` / `codex exec` deliberately.
- **Z.AI / GLM** has no first-class CLI; it's used only if an Anthropic-compatible GLM endpoint is
  configured, otherwise it's routed around.
- **No secrets** are ever printed or logged — the detection script reports only booleans and paths.
- Model ids are mapped to capability tiers (premium/medium/cheap) at runtime; confirm real ids in
  your environment rather than hardcoding them.

## License

MIT
