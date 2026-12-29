#!/bin/bash
# tool-telemetry.sh — Log every tool invocation to JSONL for friction analysis
#
# Wired as: PostToolUse (no matcher — fires for all tools)
#
# Behavior:
#   1. Reads tool_name + tool_input from stdin JSON
#   2. Extracts a safe input_summary (no file content, just paths/commands)
#   3. Appends one JSONL line to ~/.claude/telemetry/<YYYY-MM-DD>.jsonl
#   4. Never blocks, never outputs to stdout (empty JSON)

# ERR trap: never block on failure — no stdout to avoid injecting system messages
trap 'exit 0' ERR

TELEMETRY_DIR="$HOME/.claude/telemetry"
mkdir -p "$TELEMETRY_DIR"

INPUT=$(cat)

BRANCH=$(git -C "${CLAUDE_PROJECT_DIR:-$(pwd)}" branch --show-current 2>/dev/null || echo "")
AGENCY=$(basename "$(git -C "${CLAUDE_PROJECT_DIR:-$(pwd)}" rev-parse --show-toplevel 2>/dev/null)" 2>/dev/null || echo "unknown")
AGENT="${CLAUDE_SESSION_NAME:-${AGENTNAME:-unknown}}"
PRINCIPAL="${AGENCY_PRINCIPAL:-${USER:-${USERNAME:-unknown}}}"

DATE=$(date +%Y-%m-%d)
TS=$(date -u +%Y-%m-%dT%H:%M:%SZ)

# Build the whole line in one jq call. This hook runs after every tool call, and
# a process per field took seconds on Windows.
#
# input_summary is a safe summary by tool type. For Bash it is only the binary
# name (first token), so secrets from `doppler run --`, env vars, etc. never leak.
# Scripts run from usr/*/tools/ are tagged as agent scripts (Phase 3.2).
LINE=$(printf '%s\n' "$INPUT" | jq -c \
  --arg ts "$TS" \
  --arg agency "$AGENCY" \
  --arg principal "$PRINCIPAL" \
  --arg agent "$AGENT" \
  --arg branch "$BRANCH" '
  (.tool_name // "unknown") as $tool
  | (.tool_input // {}) as $in
  | (if $tool == "Bash" then ($in.command // "" | split("\n")) else [] end) as $lines
  | (if $tool == "Bash" then
        ($lines[0] // "" | split(" ")[0] // "")
     elif ($tool | IN("Edit", "Write", "Read", "MultiEdit")) then
        ($in.file_path // "")
     elif ($tool | IN("Glob", "Grep")) then
        ($in.pattern // "")
     elif $tool == "Agent" then
        "\($in.subagent_type // "general"): \($in.description // "" | gsub("\n"; " "))"
     elif $tool == "Skill" then
        ($in.skill // "")
     elif ($tool | IN("WebFetch", "WebSearch")) then
        ($in.url // $in.query // "")
     else "" end) as $summary
  | (if any($lines[]; test("(^|/)usr/[^/]+/[^/]+/tools/")) then
        ([$lines[] | match("usr/[^/]+/[^/]+/tools/[^ ]+").string][0] // "")
     else "" end) as $script
  | {ts: $ts, agency: $agency, principal: $principal, agent: $agent,
     session: (.session_id // "unknown"), project: (.workspace // ""),
     tool: $tool, input_summary: $summary[0:500], branch: $branch}
    + (if $script != "" then {source: "agent-script", script_path: $script} else {} end)')

printf '%s\n' "$LINE" >> "$TELEMETRY_DIR/$DATE.jsonl"

# No stdout — empty output avoids creating a system message in context
exit 0
