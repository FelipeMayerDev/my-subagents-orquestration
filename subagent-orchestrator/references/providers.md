# Providers, models & quota reality

Load before assigning provider/model or reasoning about quota.

## Contents
- Detection
- Execution paths (how to actually run an agent)
- Tier → model mapping
- Quota reality (unknown / cache / reservation / emergency / reset)
- Cost estimation
- Safety

## Detection

Run first; never assume availability:

```bash
bash "$SKILL_DIR/scripts/detect_providers.sh"
```

It reports, per provider: `available`, `authenticated`, `invoke` recipe, `models`, and `quota:
unknown`. `$SKILL_DIR` = this skill's directory. Cache the result (see §quota reality); re-run only
when a provider fails, quota looks near-limit, the model changed, or the task is critical.

## Execution paths (cheapest first)

1. **In-harness `task` tool (default).** Spawns subagents (scout/reviewer/task/etc) inside this
   harness. No external provider quota. Use for nearly all delegation and parallel fan-out. Pick the
   subagent type by role (read-only research → scout; review → reviewer; general → task).

2. **`claude -p` (external Claude).** Non-interactive:
   ```bash
   claude -p "<prompt>" --model <opus|sonnet|haiku> --output-format text
   ```
   `opus`=premium, `sonnet`=medium, `haiku`=cheap. Use for a genuinely independent Claude opinion or
   a specific model the harness default isn't.

3. **`codex exec` (external Codex / OpenAI).** Non-interactive:
   ```bash
   codex exec -m <model-id> --json -o /tmp/codex_last.txt "<prompt>"
   ```
   Discover real model ids from Codex config/`codex --help`; map them to premium/medium/cheap. Use
   for cross-provider diversity (e.g. Codex implements while Claude reviews).

Use external CLIs only when in-harness subagents won't satisfy the need (independent second opinion,
provider diversity, a specific model). They consume that provider's real quota; the task tool doesn't.

## Tier → model mapping

Tiers are capability classes; concrete ids differ per environment. Map at runtime:

| Tier | Claude | Codex | Z.AI |
|---|---|---|---|
| premium | opus | (premium codex id) | glm (only if configured) |
| medium  | sonnet | (medium codex id) | — |
| cheap   | haiku | (cheap codex id) | — |

Notes:
- The spec's example ids (GPT-5.6-Sol/Terra/Luna, Opus 4.8, GLM-5.3) are *placeholders*. Use the
  real ids the detection script / provider config reports. Never route on an id you haven't confirmed.
- **Z.AI / GLM has no first-class CLI here.** It is reachable only if an Anthropic-compatible GLM
  endpoint is configured (e.g. via env/base-url). If not configured, mark it unavailable and route
  around it — do not fabricate it.
- **In-harness `task`** is itself a valid "provider" for routing; treat its subagents as
  medium-capability general workers (scout = fast/cheap read-only).

## Quota reality (IMPORTANT)

No local CLI (`claude`, `codex`) exposes live usage/quota. `codex doctor` checks health, not quota.
Therefore:

```yaml
quota:
  status: unknown        # honest default here — do NOT invent numbers
  utilization: null
  remaining_ratio: null
  reset_at: null
  confidence: 0
```

Rules:
- **Never invent quota.** If you can't verify it via an official interface, it is `unknown`, not `0`.
- If a real usage interface becomes available (official CLI/API), normalize to
  `{status, utilization 0–1, remaining_ratio 0–1, reset_at, confidence}` and keep provider-specific
  numbers under `raw:`. Never relabel an unknown metric as tokens.
- **Cache** detection with a short TTL (~60s); reconsult on failure, near-limit signals, model change,
  or critical task.
- **Reservation** (conceptual): for a large job, mentally reserve premium budget for the
  highest-leverage step (final review), don't burn it in early phases.
- **Emergency mode:** if you *do* learn premium is scarce → cheap default, medium absorbs more,
  premium only for critical failures, cut redundant reviews.
- **Reset awareness:** low + reset-soon + non-urgent → consider waiting; low + reset-far → fall back
  to another provider. Never auto-wait if it needlessly harms the task.

Since live quota is unknown here, **prefer the in-harness `task` tool** (no external quota) and use
`claude -p`/`codex exec` deliberately, not by default.

## Cost estimation

Real per-token pricing is not available locally. Use qualitative levels:

```yaml
cost_estimate: { level: cheap | medium | high | unknown }
```

Never invent a price or currency figure. `premium` steps carry `high`, in-harness `task` fan-out is
`cheap`–`medium` by count.

## Safety

- Use only official interfaces for any discovery. No scraping of internal pages when an official
  interface exists.
- Never store, print, or log tokens, API keys, credentials, or auth headers. The detection script
  reports only booleans/paths, never secret contents.
- Return `unknown`/`unsupported` rather than a fabricated value.
- Log only useful metadata (task_id, provider, model, tier, role, status, escalation, duration) —
  never secrets or unnecessary private content.
