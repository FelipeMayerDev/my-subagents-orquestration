#!/usr/bin/env bash
# detect_providers.sh — deterministic provider/auth discovery for subagent-orchestrator.
# Emits normalized status to stdout. NEVER prints tokens, keys, or credential contents.
# Quota numbers are intentionally reported as `unknown`: no local CLI exposes live usage.
set -u

have() { command -v "$1" >/dev/null 2>&1; }
emit() { printf '  %s\n' "$1"; }

echo "providers:"

# ---- Claude (Anthropic) ---------------------------------------------------
echo "  claude:"
if have claude; then
  emit "  available: true"
  emit "  path: $(command -v claude)"
  if [ -n "${ANTHROPIC_API_KEY:-}" ]; then
    emit "  authenticated: true   # via ANTHROPIC_API_KEY"
  elif [ -f "$HOME/.claude/.credentials.json" ] || [ -f "$HOME/.claude.json" ]; then
    emit "  authenticated: true   # via stored session"
  else
    emit "  authenticated: unknown"
  fi
  emit "  invoke: 'claude -p \"<prompt>\" --model <opus|sonnet|haiku> --output-format text'"
  emit "  models: [opus (premium), sonnet (medium), haiku (cheap)]"
else
  emit "  available: false"
fi
emit "  quota: unknown   # no local usage command"

# ---- Codex (OpenAI) -------------------------------------------------------
echo "  codex:"
if have codex; then
  emit "  available: true"
  emit "  path: $(command -v codex)"
  # `codex login status` is official and prints no secrets ("Logged in using ...").
  if codex login status >/dev/null 2>&1; then
    emit "  authenticated: true"
  else
    emit "  authenticated: false"
  fi
  emit "  invoke: 'codex exec -m <model> --json -o <lastmsg-file> \"<prompt>\"'"
  emit "  models: discover real ids from 'codex' config; map to premium/medium/cheap"
else
  emit "  available: false"
fi
emit "  quota: unknown   # no local usage command (codex doctor checks health only)"

# ---- Z.AI (GLM) — optional, no first-class CLI ----------------------------
echo "  zai:"
if have zai || have glm; then
  emit "  available: true"
  emit "  authenticated: unknown"
else
  emit "  available: false   # no zai/glm CLI; reachable only if an Anthropic-compatible GLM endpoint is configured"
fi
emit "  quota: unknown"

# ---- In-harness subagents (always available) ------------------------------
echo "  omp_task_tool:"
emit "  available: true"
emit "  note: 'primary path — the task tool spawns in-harness subagents (scout/reviewer/etc). No external quota; cheapest for most work.'"
