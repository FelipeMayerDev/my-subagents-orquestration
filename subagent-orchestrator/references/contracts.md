# Contracts, validation & recovery

Load when running subagents, validating results, or handling conflict/failure.

## Contents
- Context management
- Handoff contract (in/out)
- Validation checklists
- Final reviewer
- Consensus
- Conflict resolution
- Failure recovery
- Early termination

## Context management

Each subagent receives only what it needs — never the whole conversation:

```
TASK · RELEVANT CONTEXT · CONSTRAINTS · INPUTS · EXPECTED OUTPUT · SUCCESS CRITERIA
```

Large payloads → pass by reference (`local://…`, `artifact://…`, file paths), not pasted inline.

## Handoff contract

Input to an agent:
```yaml
agent_task:
  id: unique-id
  role: implementer
  objective: ...
  context: ...
  constraints: [ ... ]
  inputs: [ ... ]
  expected_output: ...
  success_criteria: [ ... ]
  failure_conditions: [ ... ]
```

Output from an agent:
```yaml
agent_result:
  id: ...
  status: success | partial | failed
  confidence: 0-100
  summary: ...
  result: ...
  assumptions: [ ... ]
  risks: [ ... ]
  unresolved: [ ... ]
  validation: [ ... ]
```

## Validation checklists

- **Code:** lint · typecheck · tests · build · runtime verification.
- **Architecture:** requirements coverage · failure modes · security · scalability · operational
  complexity · cost.
- **Research:** source quality · contradiction detection · freshness · evidence coverage.

Validate against the task's own `success_criteria`. A cheap `validator` role can run mechanical
checks; escalate the *judgment* only when checks fail or disagree.

## Final reviewer (high-criticality only)

Independent review asking:
1. Does the result satisfy every requirement?
2. Any contradictions?
3. Are the assumptions justified?
4. Any hidden failure modes?
5. Is there a simpler solution?
6. Does the implementation actually work?
7. Is the complexity justified?
8. Does it fit the original context?

## Consensus

Agreement is not proof. Three agents agreeing can be three agents wrong the same way. Weight:
```
agreement + evidence + validation
```
not agreement alone. Prefer diverse models (see routing.md §diversity) when the decision is critical.

## Conflict resolution

1. Identify the disagreement precisely.
2. Classify: factual vs architectural.
3. Collect evidence.
4. Compare assumptions.
5. Run targeted verification.
6. Escalate only if still unresolved.

Do NOT rerun all agents. Spawn one targeted adjudicator with just the conflicting claims + evidence.

## Failure recovery

On agent failure:
1. Classify the failure.
2. Decide whether retry is worth it.
3. Don't repeat the identical attempt.
4. Change model/provider when warranted.
5. Preserve useful context.
6. Continue the workflow.

Failure classes: timeout · provider unavailable · quota exhausted · context overflow · invalid
output · logic failure · tool failure · implementation failure. Match the recovery to the class
(e.g. quota exhausted → switch provider, not retry; context overflow → trim/split, not escalate).

## Early termination

Stop when: `requirements satisfied + validation passed + confidence acceptable`. Don't keep spawning
agents to raise confidence marginally — that is the over-engineering this skill exists to prevent.
