---
name: subagent-orchestrator
description: >-
  Cost×benefit orchestration for multi-agent work. Use this skill whenever a task
  is big or risky enough to consider spawning subagents, delegating across models,
  or picking which model/provider to use — including "orchestrate", "use subagents",
  "parallelize this", "decompose this task", "which model should do X", "review this
  independently", "spawn a team of agents", or any time you must decide between one
  agent and many, or between a cheap and an expensive model. It decides IF subagents
  are needed, HOW MANY, WHICH roles, and WHICH model/provider (Claude, Codex, in-harness
  task tool) gives sufficient quality at the lowest cost and quota. Prefer it over ad-hoc
  fan-out so you don't overspend premium models or spawn agents that don't earn their cost.
---

# Subagent Orchestrator

Turn a task into the **minimum** amount of AI work that produces a reliable, excellent result.

> Use the cheapest model capable of the task with acceptable reliability. Escalate only when
> the expected gain justifies the cost. Add an agent only while `expected_gain > added_cost`.

This is an anti-over-engineering skill. The failure mode it prevents is: 8 premium agents on a
CRUD. The default is **one agent, one cheap-to-medium model**. Everything below is the
justification you must clear before spending more.

## Core loop

```
ANALYZE → is it simple? → yes → cheapest capable model, execute, validate, escalate-if-failed → DONE
                        → no  → decompose → count → assign models → parallelize → execute
                                → validate → resolve conflicts → escalate-if-failed
                                → final review (only if critical) → early-terminate
```

## Step 1 — Analyze the task

Score each 0–100 (rough is fine): `complexity, ambiguity, risk, reasoning_depth, context_size,
parallelizability, verification_need, cost_of_failure`.

`criticality = normalize(complexity + ambiguity + risk + cost_of_failure + verification_need)` → 0–100.

```
criticality 0–30  → cheap tier
            31–55 → medium tier
            56–75 → medium + selective premium (e.g. premium only for review)
            76–100→ premium + independent validation
```

A **simple but high-risk** task can still need a premium reviewer. Score is guidance, not law.
Full dimension table and bands: `references/routing.md`.

## Step 2 — One agent or many?

**One agent** (no subagents) when: simple; no real parallelism; decomposition adds overhead;
context must stay shared whole; one model resolves it reliably. This is the default — most tasks.

**Subagents** when: independent sub-tasks exist; multiple specialties needed; independent opinions
raise reliability; parallelism cuts latency; implementation and review must be separated.

Count heuristic (apply *minimum sufficient*, never *maximum possible*):

```
criticality 0–20 → 0–1   21–40 → 1–2   41–60 → 2–4   61–80 → 3–6   81–100 → 4–8
```

Before adding the next agent: `expected_information_gain > additional_cost`? No → stop.

## Step 3 — Roles → tier

Assign by role, not by "this is important". Roles: architect, researcher, planner, implementer,
debugger, database-specialist, security-reviewer, performance-reviewer, tester,
documentation-writer, critic, validator, integrator, final-reviewer.

Each role has a preferred tier order (e.g. `implementer: [medium, premium]`,
`tester: [cheap, medium]`, `security-reviewer: [premium, medium]`). Full map: `references/routing.md`.

**Before choosing premium, answer:** *why can't a medium model do this reliably?* Valid: deep
reasoning, high ambiguity, high risk, security, cross-agent conflict, repeated lower-tier failure,
need for independent review. Invalid: "it's better", "it's important", "quota is free".

## Step 4 — Pick provider + model

Run `scripts/detect_providers.sh` to learn what's actually available/authenticated. Then map
tier → concrete model per `references/providers.md`. Routing signal:
`capability + quota + health + cost + latency + specialization`. On equal capability, favor the
provider with more remaining quota. **Live quota is `unknown` here** — no local CLI exposes it; treat
it as unknown, cache detection, and degrade gracefully (see providers.md, §quota reality).

Three execution paths (cheapest first):
- **In-harness `task` tool** — default. Spawns scout/reviewer/etc subagents, no external quota. Use
  for nearly all delegation.
- **`claude -p` / `codex exec`** — cross-provider diversity or a specific external model. Costs that
  provider's quota. Use only when in-harness won't do (independent second opinion, provider diversity).

## Step 5 — Parallelize vs sequence

Parallel when tasks are independent, share no mutable state, all inputs ready, or independent
opinions help. Sequential when outputs feed inputs.

```
parallel:  Task ─┬ architecture ─┐
                 ├ security      ├→ integrator → premium review
                 └ performance   ┘
sequential: requirements → architecture → implementation → tests → review
```

Dispatch real concurrent work as ONE `task` batch (see Delegation gates in your harness rules).

## Step 6 — Diversity (only when it pays)

For critical decisions use *different* models for independent opinions (Claude + Codex) instead of
the same model three times. Trigger only when `risk ≥ 60` OR `ambiguity ≥ 60` OR
`cost_of_failure` high. Never force diversity on simple tasks.

## Step 7 — Escalate on failure, not on "could be better"

```
cheap → (validate) → fail → medium → (validate) → fail → premium (deep analysis)
```

Never silently retry the same model. The next attempt must carry: the prior error, the failure
reason, hypotheses, relevant context. Escalate when validation/tests fail, ambiguity persists,
agents materially disagree, confidence is low, a security risk appears, or lower tiers repeatedly
failed. Do NOT escalate merely to gild a passing result. Triggers: `references/routing.md`.

## Step 8 — Validate, resolve, terminate

- **Validate** every result against its success criteria (code: lint/typecheck/tests/build/runtime;
  arch: requirements/failure-modes/security/scale/cost; research: sources/freshness/contradictions).
- **Conflict** → run a *targeted* adjudicator; don't rerun everyone.
- **Consensus ≠ proof.** Weight `agreement + evidence + validation`, not agreement alone.
- **Final reviewer** — only for high-criticality tasks; independent, asks the 8 review questions.
- **Early termination** — stop when `requirements satisfied + validation passed + confidence
  acceptable`. Don't spawn agents to nudge confidence marginally.

Contracts, checklists, review questions, failure-recovery: `references/contracts.md`.

## Output: the execution plan

For non-trivial tasks, emit a plan before executing (mode, task scores, strategy, per-agent
role/provider/model/tier + one-line reason, validation, escalation, cost level). Schema and a
worked example: `references/routing.md` (§execution plan).

## Cost modes

`economy` (cheap-first, premium needs explicit justification, fewer agents, more sequential
escalation), `balanced` (default — proportional to risk), `quality` (more independent opinions,
more premium, cross-provider validation). Details: `references/routing.md`.

## Context discipline

Give each subagent only: TASK, RELEVANT CONTEXT, CONSTRAINTS, INPUTS, EXPECTED OUTPUT, SUCCESS
CRITERIA. Never forward the whole conversation. Handoff contract: `references/contracts.md`.

## References

- `references/routing.md` — analysis dims, criticality bands, role→tier map, count/diminishing
  returns, escalation triggers, parallelization, diversity, cost modes, execution-plan schema.
- `references/contracts.md` — context/handoff contract, validation checklists, final-reviewer
  questions, consensus, conflict resolution, failure recovery, early termination.
- `references/providers.md` — real detected providers, tier→model mapping, invocation recipes,
  quota reality (unknown/cache/reservation/emergency/reset), qualitative cost, safety.
- `scripts/detect_providers.sh` — deterministic availability/auth discovery. Run before routing.
