#!/usr/bin/env bats
#
# .claude/hooks/plan-capture.py: saves plans under agency/workstreams/.

load 'test_helper'

setup() {
    export BATS_TEST_TMPDIR="$(mktemp -d)"
    test_isolation_setup
    HOOK="${REPO_ROOT}/.claude/hooks/plan-capture.py"
    PROJ="${BATS_TEST_TMPDIR}/proj"
    mkdir -p "$PROJ/agency/workstreams/web" "$PROJ/agency/tools"
    cat > "$PROJ/agency/tools/agent-identity" <<'STUB'
#!/bin/bash
echo '{"repo":"shop","principal":"lan","agent":"web-dev"}'
STUB
    cd "$PROJ"
    git init --quiet
    git checkout --quiet -b web
    export CLAUDE_PROJECT_DIR="$PROJ"
    unset PYTHONUTF8 PYTHONIOENCODING
    # The shape Claude Code writes: role and content nested under "message"
    printf '%s\n' \
        '{"type":"user","message":{"role":"user","content":"Làm trang giỏ hàng"}}' \
        '{"type":"assistant","message":{"role":"assistant","content":[{"type":"tool_use","name":"ExitPlanMode","input":{"plan":"# Kế hoạch giỏ hàng"}}]}}' \
        > transcript.jsonl
}

run_hook() {
    printf '{"permission_mode":"%s","task_subject":"%s","transcript_path":"transcript.jsonl"}' "$1" "$2" > input.json
    run python3 "$HOOK" < input.json
}

@test "plan-capture hook: saves the plan in the branch's workstream, with text intact" {
    run_hook plan "Cart page"
    assert_success
    assert_output_contains "agency/workstreams/web/plan-web-cart-page-"
    local saved
    saved=$(echo agency/workstreams/web/plan-web-cart-page-*.md)
    grep -q "Kế hoạch giỏ hàng" "$saved"
    grep -q "^principal: lan$" "$saved"
    grep -q "^agent: shop/lan/web-dev$" "$saved"
    [ ! -e claude ]
}

@test "plan-capture hook: uses the agency workstream when no other matches" {
    git checkout --quiet -b unrelated
    run_hook plan "Giỏ hàng"
    assert_success
    ls agency/workstreams/agency/plan-agency-*.md
}

@test "plan-capture hook: does nothing outside plan mode" {
    run_hook default "Cart page"
    assert_success
    [ -z "$output" ]
    [ -z "$(ls agency/workstreams/web)" ]
}
