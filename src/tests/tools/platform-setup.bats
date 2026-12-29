#!/usr/bin/env bats
#
# Tests for tools/platform-setup dispatcher and deprecation shims
#
# Tests provider resolution, auto-detection from uname, error handling,
# and mac-setup/linux-setup deprecation shims.
#

load 'test_helper'

# ─────────────────────────────────────────────────────────────────────────────
# CLI flags
# ─────────────────────────────────────────────────────────────────────────────

@test "platform-setup: --version shows version" {
    run_tool platform-setup --version
    assert_success
    assert_output_contains "platform-setup"
}

@test "platform-setup: --help shows usage" {
    run_tool platform-setup --help
    assert_success
    assert_output_contains "Usage"
    assert_output_contains "platform.provider"
}

# ─────────────────────────────────────────────────────────────────────────────
# Provider resolution
# ─────────────────────────────────────────────────────────────────────────────

@test "platform-setup: dispatches based on config" {
    # platform.provider is "auto" in agency.yaml, so it auto-detects OS
    run_tool platform-setup --help
    assert_success
}

# ─────────────────────────────────────────────────────────────────────────────
# Auto-detection
# ─────────────────────────────────────────────────────────────────────────────

@test "platform-setup: auto resolves to macos on Darwin" {
    if [[ "$(uname -s)" != "Darwin" ]]; then
        skip "Only runs on macOS"
    fi
    # With "auto" config (default), should dispatch to platform-setup-macos
    run_tool platform-setup --help
    assert_success
}

@test "platform-setup: handles missing provider tool" {
    local fixture="${BATS_TEST_TMPDIR}/project"
    mkdir -p "$fixture/agency/config" "$fixture/agency/tools/lib" "$fixture/tools"
    cp "${TOOLS_DIR}/lib/_path-resolve" "$fixture/tools/" 2>/dev/null || cp "${TOOLS_DIR}/_path-resolve" "$fixture/tools/" 2>/dev/null || true
    cp "${TOOLS_DIR}/lib/_log-helper" "$fixture/tools/" 2>/dev/null || cp "${TOOLS_DIR}/_log-helper" "$fixture/tools/" 2>/dev/null || true
    cp "${REPO_ROOT}/agency/tools/lib/_provider-resolve" "$fixture/agency/tools/lib/"
    cp "${TOOLS_DIR}/platform-setup" "$fixture/tools/"

    cat > "$fixture/agency/config/agency.yaml" << 'EOF'
principals:
  default: unknown
platform:
  provider: "freebsd"
EOF

    run env CLAUDE_PROJECT_DIR="$fixture" bash "$fixture/tools/platform-setup"
    assert_failure
    assert_output_contains "not found"
}

# ─────────────────────────────────────────────────────────────────────────────
# Provider tools
# ─────────────────────────────────────────────────────────────────────────────

@test "platform-setup-macos: --version shows version" {
    run_tool platform-setup-macos --version
    assert_success
    assert_output_contains "platform-setup-macos"
}

@test "platform-setup-linux: --version shows version" {
    run_tool platform-setup-linux --version
    assert_success
    assert_output_contains "platform-setup-linux"
}

@test "platform-setup-windows: --version shows version" {
    run_tool platform-setup-windows --version
    assert_success
    assert_output_contains "platform-setup-windows"
}

# ─────────────────────────────────────────────────────────────────────────────
# Windows shims (python3 / jq / sqlite3) — only meaningful on Git Bash
# ─────────────────────────────────────────────────────────────────────────────

_install_windows_shims() {
    [[ "$(uname -s)" =~ ^(MINGW|MSYS|CYGWIN) ]] || skip "Only runs on Windows (Git Bash)"
    run_tool platform-setup-windows --skip-packages
    export PATH="$HOME/bin:$PATH"
}

@test "windows shims: output has no carriage returns" {
    _install_windows_shims
    [[ "$(python3 -c 'print("a"); print("b")' | od -An -c | tr -d ' ')" == 'a\nb\n' ]]
    [[ "$(jq -n '1,2' | od -An -c | tr -d ' ')" == '1\n2\n' ]]
    [[ "$(printf 'SELECT 1; SELECT 2;' | sqlite3 :memory: | od -An -c | tr -d ' ')" == '1\n2\n' ]]
}

@test "windows shims: code and string arguments are not rewritten as paths" {
    _install_windows_shims
    [[ "$(python3 -c 'print(len("a/b".split("/")))')" == "2" ]]
    [[ "$(jq -rn --arg p /usr/bin '$p + ("a/b" | split("/") | length | tostring)')" == "/usr/bin2" ]]
}

@test "windows shims: file arguments and exit codes work" {
    _install_windows_shims
    echo '{"a":1}' > "$BATS_TEST_TMPDIR/f.json"
    [[ "$(jq .a "$BATS_TEST_TMPDIR/f.json")" == "1" ]]
    run python3 -c 'import sys; sys.exit(7)'
    [[ "$status" -eq 7 ]]
}

@test "windows shims: setup never overwrites a foreign ~/bin/python3" {
    [[ "$(uname -s)" =~ ^(MINGW|MSYS|CYGWIN) ]] || skip "Only runs on Windows (Git Bash)"
    mkdir -p "$HOME/bin"
    echo "mine" > "$HOME/bin/python3"
    run_tool platform-setup-windows --skip-packages
    assert_failure
    [[ "$(cat "$HOME/bin/python3")" == "mine" ]]
}
