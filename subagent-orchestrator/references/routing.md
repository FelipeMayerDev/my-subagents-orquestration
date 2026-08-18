# Routing reference

Tables and policies behind the SKILL.md decisions. Load when you need the full numbers.

## Contents
- Task analysis dimensions
- Criticality → tier policy
- Agent count & diminishing returns
- Roles → tier map
- Escalation triggers
- Parallelization rules
- Diversity rules
- Cost modes
- Execution-plan schema + example

## Task analysis dimensions

Score each 0–100. Estimation is fine; don't over-measure a cheap task.

| Dimension | Meaning |
|---|---|
| complexity | intrinsic difficulty of the problem |
| ambiguity | how underspecified the requirements are |
| risk | blast radius if the output is wrong |
| reasoning_depth | chains of inference required |
| context_size | how much material must be held at once |
| parallelizability | how cleanly it splits into independent parts |
| verification_need | how much independent checking the result warrants |
| implementation_effort | raw amount of mechanical work |
| cost_of_failure | downstream damage of a wrong-but-shipped result |

Complexity bands: 0–20 Simple · 21–40 Low · 41–60 Medium · 61–80 High · 81–100 Very High.
Never route on a single score in isolation — a simple task with high `cost_of_failure` still earns a reviewer.

## Criticality → tier

```
criticality = normalize( complexity + ambiguity + risk + cost_of_failure + verification_need )  # 0–100

0–30   → cheap
31–55  → medium
56–75  → medium + selective premium (premium reserved for the highest-leverage step, e.g. review)
76–100 → premium + independent validation
```

## Agent count & diminishing returns

```
criticality 0–20 → 0–1   21–40 → 1–2   41–60 → 2–4   61–80 → 3–6   81–100 → 4–8
```

Rule: **minimum sufficient agents**, not maximum possible. Before spawning the next agent, require
`expected_information_gain > additional_cost`. If false, stop.

- Bad: 8 agents to review a simple CRUD.
- Good: 1 implementer + 1 reviewer.
- Justified for complex architecture: architect + alternative-architect + security-reviewer +
  database-specialist + final-reviewer.

## Roles → tier (preferred order)

```yaml
architect:            [premium, medium]
researcher:           [medium, cheap]
planner:              [medium, cheap]
implementer:          [medium, premium]
debugger:             [medium, premium]
database-specialist:  [medium, premium]
security-reviewer:    [premium, medium]
performance-reviewer: [medium, premium]
tester:               [cheap, medium]
documentation-writer: [cheap, medium]
critic:               [medium, premium]
validator:            [cheap, medium]
integrator:           [medium, premium]
final-reviewer:       [premium, medium]
```

Gate for premium: answer *"why can't a medium model do this reliably?"* Valid reasons: high
ambiguity, deep reasoning, high risk, security, cross-agent conflict, repeated lower-tier failure,
need for independent review. Invalid: "it's better" / "it's important" / "quota is available".

## Escalation triggers

Escalate one tier (cheap→medium→premium) when:
- validation or tests failed;
- requirements remain ambiguous after an attempt;
- agents disagree materially;
- confidence is low;
- the problem demonstrably needs deeper reasoning;
- a security risk surfaced;
- multiple lower-tier attempts failed.

Never re-run the same model blindly after a failure. The next attempt MUST include: prior error,
failure reason, hypotheses, relevant context. Do not escalate just because output "could be better".

## Parallelization

Parallel when: tasks independent · no shared mutable state · all inputs available · independent
opinions useful. Sequential when outputs feed the next stage's inputs.

Pipelines:
```
software:     ANALYZE → PLAN → IMPLEMENT → TEST → REVIEW → FIX
architecture: ANALYZE → PARALLEL EXPERT OPINIONS → COMPARE → INTEGRATE → PREMIUM REVIEW
```
Dispatch genuinely concurrent slices as a single batch; decide cross-slice interfaces up front and
state them in the shared context so agents don't have to negotiate.

## Diversity

Use different models for independent opinions (e.g. Claude + Codex) instead of the same model N
times — but only when `risk ≥ 60` OR `ambiguity ≥ 60` OR `cost_of_failure` is high. Provider
diversity (Claude→architecture, Codex→implementation, independent→critique) is a tool, not an
obligation. Never force it on simple tasks.

## Cost modes

| Mode | Behavior |
|---|---|
| economy | cheap-first; medium only when needed; premium requires explicit justification; fewer agents; more sequential escalation |
| balanced (default) | cheap for simple, medium for normal engineering, selective premium, validation proportional to risk |
| quality | more independent opinions, more premium, cross-provider validation, deeper review |

Also: **emergency mode** when premium quota is very low → cheap becomes default, medium absorbs more,
premium reserved for critical failures, redundant reviews cut. **Reset awareness** → if remaining is
low and reset is minutes away and the task isn't urgent, consider waiting; if reset is far, fall back
to another provider. Never wait automatically if it needlessly harms the task.

## Execution-plan schema

Emit before executing non-trivial tasks:

```yaml
execution_plan:
  mode: balanced
  task: { complexity: 72, ambiguity: 48, risk: 65, parallelizable: 80 }
  strategy: parallel_then_review
  agents:
    - { id: architecture,   role: architect,          provider: claude, model: opus,   tier: premium, reason: "High architectural complexity" }
    - { id: implementation, role: implementer,        provider: task,   model: default, tier: medium,  reason: "No premium reasoning needed" }
    - { id: security,       role: security-reviewer,  provider: codex,  model: <premium-id>, tier: premium, reason: "Independent security analysis" }
    - { id: tests,          role: tester,             provider: task,   model: default, tier: cheap,   reason: "Mechanical test generation" }
  validation: { required: true, final_reviewer: true }
  escalation: { enabled: true }
  estimated_cost: { level: medium }
```

### Worked examples

```
CRUD simple        → 1 cheap implement (+ cheap tests), or just do it inline. No orchestration.
JWT auth           → medium implement, cheap tests, medium review. Escalate to premium only on failure.
Complex SaaS arch  → premium architect + premium alt-architect + independent risk analysis
                     + medium db + medium ops → premium integrator → final review.
Hard prod bug      → medium initial analysis + medium infra + premium root-cause
                     + independent hypothesis → premium reviewer.
```
