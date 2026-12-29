#!/usr/bin/env bats
#
# agent-launch: opens one terminal window per agent, in the agent's worktree.
# Stubs stand in for the system's window-opening commands.

load 'test_helper'

setup() {
    export BATS_TEST_TMPDIR="$(mktemp -d)"
    test_isolation_setup
    PROJ="${BATS_TEST_TMPDIR}/my proj"
    BIN="${BATS_TEST_TMPDIR}/bin"
    export CALLS="${BATS_TEST_TMPDIR}/calls.txt"
    export FAKE_OS="MINGW64_NT-10.0"
    mkdir -p "$PROJ/agency/tools/lib" "$BIN"
    cp "${REPO_ROOT}/agency/tools/agent-launch" "$PROJ/agency/tools/"
    cp "${REPO_ROOT}/agency/tools/lib/_log-helper" "$PROJ/agency/tools/lib/"
    local agent
    for agent in web api; do
        mkdir -p "$PROJ/.claude/worktrees/$agent/.claude/agents/lan"
        echo "name: $agent" > "$PROJ/.claude/worktrees/$agent/.claude/agents/lan/$agent.md"
    done
    printf '#!/bin/bash\necho "$FAKE_OS"\n' > "$BIN/uname"
    printf '#!/bin/bash\nexit 0\n' > "$BIN/claude"
    printf '#!/bin/bash\necho "W:$2"\n' > "$BIN/cygpath"
    cat > "$BIN/powershell.exe" <<'STUB'
#!/bin/bash
echo "$AGENCY_LAUNCH_DIR|$AGENCY_LAUNCH_ARGS|session=${CLAUDE_CODE_SESSION_ID:-}|project=${CLAUDE_PROJECT_DIR:-}|config=${CLAUDE_CONFIG_DIR:-}" >> "$CALLS"
STUB
    printf '#!/bin/bash\necho "${@: -1}" >> "$CALLS"\n' > "$BIN/osascript"
    chmod +x "$BIN"/*
    export PATH="$BIN:$PATH"
    cd "$PROJ"
}

@test "agent-launch: opens each agent in its own worktree on Windows" {
    run ./agency/tools/agent-launch web api
    assert_success
    [ "$(wc -l < "$CALLS")" -eq 2 ]
    grep -qF 'my proj/.claude/worktrees/web|/k title web & claude --agent web "Start from your handoff"|' "$CALLS"
    grep -qF 'my proj/.claude/worktrees/api|/k title api & claude --agent api "Start from your handoff"|' "$CALLS"
}

@test "agent-launch: the new session does not inherit the caller's session" {
    export CLAUDE_CODE_SESSION_ID=old CLAUDE_PROJECT_DIR=/old CLAUDE_CONFIG_DIR=/keep
    run ./agency/tools/agent-launch web
    assert_success
    grep -qF '|session=|project=|config=/keep' "$CALLS"
}

@test "agent-launch: uses Terminal on macOS, with the folder quoted" {
    export FAKE_OS=Darwin
    run ./agency/tools/agent-launch web
    assert_success
    grep -qF 'my\ proj/.claude/worktrees/web && claude --agent web "Start from your handoff"' "$CALLS"
}

@test "agent-launch: elsewhere it prints the command and fails" {
    export FAKE_OS=Linux
    run ./agency/tools/agent-launch web
    assert_failure
    assert_output_contains 'claude --agent web "Start from your handoff"'
}

@test "agent-launch: starts nothing when one of the agents is not ready" {
    run ./agency/tools/agent-launch web missing
    assert_failure
    assert_output_contains "missing has no worktree"
    [ ! -e "$CALLS" ]

    rm -rf .claude/worktrees/api/.claude/agents
    run ./agency/tools/agent-launch web api
    assert_failure
    assert_output_contains "api is not registered"
    [ ! -e "$CALLS" ]
}

@test "agent-launch: rejects unsafe names and needs at least one" {
    run ./agency/tools/agent-launch 'web&calc'
    assert_failure
    assert_output_contains "invalid agent name"
    run ./agency/tools/agent-launch
    assert_failure
    assert_output_contains "Usage:"
    [ ! -e "$CALLS" ]
}
