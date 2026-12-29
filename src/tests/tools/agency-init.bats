#!/usr/bin/env bats
#
# Tests for agency init preconditions and behavior
#
# Tests precondition checks (no .git, no .claude, wrong branch,
# already initialized), help output, and flag validation.
#

load 'test_helper'

# Helper: run agency subcommand
run_agency() {
    run "${TOOLS_DIR}/agency" "$@"
}

# ─────────────────────────────────────────────────────────────────────────────
# Help and flags
# ─────────────────────────────────────────────────────────────────────────────

@test "agency init: --help shows usage" {
    run_agency init --help
    assert_success
    assert_output_contains "Usage"
    assert_output_contains "agency init"
}

@test "agency init: unknown flag fails" {
    run_agency init --nonexistent
    assert_failure
    assert_output_contains "Unknown option"
}

# ─────────────────────────────────────────────────────────────────────────────
# Precondition checks
# ─────────────────────────────────────────────────────────────────────────────

@test "agency init: fails without .git directory" {
    local tmpdir
    tmpdir=$(mktemp -d)
    mkdir -p "$tmpdir/.claude"
    run_agency init "$tmpdir"
    assert_failure
    assert_output_contains "Not a git repo"
    rm -rf "$tmpdir"
}

@test "agency init: succeeds on bare repo without .claude directory" {
    # agency init creates .claude/ if missing (updated behavior — used to fail)
    # Use a clean project name (no dots/uppercase — validator rejects those)
    local tmpdir="${BATS_TEST_TMPDIR}/test-workshop"
    mkdir -p "$tmpdir"
    git -C "$tmpdir" init -b main 2>/dev/null
    run_agency init "$tmpdir"
    assert_success
    [[ -d "$tmpdir/.claude" ]]
}

@test "agency init: a new project can hand its first skeleton to an agent" {
    # The captain coded the skeleton itself because no other agent could be made.
    local dir="${BATS_TEST_TMPDIR}/test-handover"
    mkdir -p "$dir"
    git -C "$dir" init -b main 2>/dev/null
    git -C "$dir" config user.email "test@test.invalid"
    git -C "$dir" config user.name "test"
    run_agency init "$dir" --principal testkim
    assert_success
    grep -q "do not write application code" "$dir/.claude/agents/testkim/captain.md"
    grep -q "Who Writes Code" "$dir/agency/CLAUDE-THEAGENCY.md"

    cd "$dir"
    run ./agency/tools/agent-create web test-handover --type=tech-lead
    assert_success
    run ./agency/tools/agent-create helper test-handover
    assert_success
    git add .claude usr agency
    git commit -q -m "agents"
    AGENCY_PROJECT_ROOT="$dir" run ./agency/tools/worktree-create web
    assert_success
    assert_output_contains "claude --agent web"
    [[ -f .claude/worktrees/web/.claude/agents/testkim/web.md ]]
    [[ -f .claude/worktrees/web/usr/testkim/web/web-handoff.md ]]
    # The worktree must not show up as an untracked file on the main checkout
    [[ -z "$(git status --porcelain -- .claude)" ]]
}

@test "agency.cmd: runs the CLI from Command Prompt" {
    command -v cmd.exe >/dev/null 2>&1 || skip "Windows only"
    local tool
    tool="$(cygpath -w "${TOOLS_DIR}/agency.cmd")"
    MSYS_NO_PATHCONV=1 run cmd.exe /d /c "$tool" help
    assert_success
    assert_output_contains "The Agency CLI"
    MSYS_NO_PATHCONV=1 run cmd.exe /d /c "$tool" nosuch
    assert_failure
    assert_output_contains "Unknown command"
}

@test "agency init: registers every quality-gate reviewer" {
    local dir="${BATS_TEST_TMPDIR}/test-reviewers" class name
    mkdir -p "$dir"
    git -C "$dir" init -b main 2>/dev/null
    run_agency init "$dir" --principal lan
    assert_success
    for class in "$dir"/agency/agents/reviewer-*/agent.md; do
        name=$(basename "$(dirname "$class")")
        grep -q "^name: $name$" "$dir/.claude/agents/lan/$name.md"
        grep -q "^description: ." "$dir/.claude/agents/lan/$name.md"
        grep -q "^model: ." "$dir/.claude/agents/lan/$name.md"
        # Each reviewer the skill launches must be one of these
    done
    for name in $(grep -oE 'subagent_type: `reviewer-[a-z]+' "${REPO_ROOT}/.claude/skills/quality-gate/SKILL.md" | sed 's/.*`//' | sort -u); do
        [ -f "$dir/.claude/agents/lan/$name.md" ]
    done
}

@test "register_reviewers: fills in what an older project lacks, keeps the rest" {
    local dir="${BATS_TEST_TMPDIR}/older"
    mkdir -p "$dir/agency/agents" "$dir/.claude/agents/lan"
    cp -R "${REPO_ROOT}"/agency/agents/reviewer-* "$dir/agency/agents/"
    echo "mine" > "$dir/.claude/agents/lan/reviewer-code.md"
    source "${REPO_ROOT}/agency/tools/lib/_register-reviewers"
    register_reviewers "$dir" "$dir/.claude/agents/lan"
    [ "$(cat "$dir/.claude/agents/lan/reviewer-code.md")" = "mine" ]
    [ -f "$dir/.claude/agents/lan/reviewer-scorer.md" ]
}

@test "agency init: records the repo name only when there is no git remote" {
    local dir
    for dir in test-local test-remote; do
        mkdir -p "${BATS_TEST_TMPDIR}/$dir"
        git -C "${BATS_TEST_TMPDIR}/$dir" init -b main 2>/dev/null
    done
    git -C "${BATS_TEST_TMPDIR}/test-remote" remote add origin https://github.com/test-org/other-name.git

    run_agency init "${BATS_TEST_TMPDIR}/test-local"
    assert_success
    grep -A1 '^repo:' "${BATS_TEST_TMPDIR}/test-local/agency/config/agency.yaml" | grep -q 'name: "test-local"'

    run_agency init "${BATS_TEST_TMPDIR}/test-remote"
    assert_success
    ! grep -q '^repo:' "${BATS_TEST_TMPDIR}/test-remote/agency/config/agency.yaml"
}

@test "agency init: fails when already initialized" {
    local tmpdir
    tmpdir=$(mktemp -d)
    git -C "$tmpdir" init -b main 2>/dev/null
    # Local identity: test_isolation nulls global/system git config, so a commit
    # here needs explicit user.* — git's ambient auto-identity is unavailable in
    # a hermetic/container run (#42).
    git -C "$tmpdir" config user.email "test@test.invalid"
    git -C "$tmpdir" config user.name "test"
    git -C "$tmpdir" commit --allow-empty -m "init" 2>/dev/null
    mkdir -p "$tmpdir/.claude" "$tmpdir/agency/config"
    echo "framework:" > "$tmpdir/agency/config/agency.yaml"
    run_agency init "$tmpdir"
    assert_failure
    assert_output_contains "already initialized"
    rm -rf "$tmpdir"
}

@test "agency init: --principal requires value" {
    run_agency init --principal
    assert_failure
    assert_output_contains "requires a value"
}

@test "agency init: --project requires value" {
    run_agency init --project
    assert_failure
    assert_output_contains "requires a value"
}

@test "agency init: --timezone requires value" {
    run_agency init --timezone
    assert_failure
    assert_output_contains "requires a value"
}

# ─────────────────────────────────────────────────────────────────────────────
# Update subcommand
# ─────────────────────────────────────────────────────────────────────────────

@test "agency update: --help shows usage" {
    run_agency update --help
    assert_success
    assert_output_contains "Usage"
    assert_output_contains "agency update"
}

@test "agency update: fails when not initialized" {
    local tmpdir
    tmpdir=$(mktemp -d)
    git -C "$tmpdir" init -b main 2>/dev/null
    mkdir -p "$tmpdir/.claude"
    run_agency update "$tmpdir"
    assert_failure
    assert_output_contains "not initialized"
    rm -rf "$tmpdir"
}

@test "agency update: --dry-run succeeds on this repo" {
    run_agency update --dry-run
    assert_success
    assert_output_contains "Dry Run Complete"
}

@test "agency update: unknown flag fails" {
    run_agency update --nonexistent
    assert_failure
    assert_output_contains "Unknown option"
}
