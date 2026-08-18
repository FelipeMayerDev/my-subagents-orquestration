# my-subagents-orquestration

A cost×benefit **subagent orchestration** skill for AI coding agents (Claude Code / omp and
compatible harnesses).

It turns a task into the *minimum* amount of AI work that produces a reliable result: it decides
**whether** subagents are needed, **how many**, **which roles**, and **which model/provider**
(in-harness `task` tool, `claude`, `codex`) gives sufficient quality at the lowest cost and quota —
then escalates only when the expected gain justifies the cost.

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
```

## Install

The skill is a self-contained directory. Install it by copying `subagent-orchestrator/` into the
skills directory your agent scans.

### Option A — manual copy (works everywhere)

Clone, then copy into your skills directory:

```bash
git clone https://github.com/FelipeMayerDev/my-subagents-orquestration.git
```

Then copy `subagent-orchestrator/` into whichever of these your agent uses:

| Agent / harness | Skills directory |
|---|---|
| omp            | `~/.omp/agent/skills/` |
| Claude Code    | `~/.claude/skills/`    |
| Project-local  | `<repo>/.claude/skills/` or `<repo>/.agents/skills/` |

Example (omp):

```bash
cp -r my-subagents-orquestration/subagent-orchestrator ~/.omp/agent/skills/
```

Restart your agent session (skills are registered at session start). The skill then triggers on
prompts like "orchestrate this", "use subagents", "parallelize this", "which model should do X",
or any decision between one agent and many.

### Option B — skills CLI

If you use the [skills](https://skills.sh) package manager:

```bash
npx skills add FelipeMayerDev/my-subagents-orquestration@subagent-orchestrator -g -y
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
