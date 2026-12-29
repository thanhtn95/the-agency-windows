#!/usr/bin/env bats
#
# secrets-scan — must find planted secrets in both modes and never print them.
#
# What Problem: the full scan looked up "<root>/<root>/file", so it reported
# "No secrets detected" for any repo, and a pattern starting with "-" was read as
# a grep option, so private keys were never found in either mode.
#
# The fake secrets are assembled at run time so this file does not match itself.

load 'test_helper'

setup() {
    test_isolation_setup
    REPO="${BATS_TEST_TMPDIR}/repo"
    mkdir -p "$REPO/agency/tools/lib"
    cp "${TOOLS_DIR}/secrets-scan" "$REPO/agency/tools/"
    cp "${TOOLS_DIR}/lib/_colors" "$REPO/agency/tools/lib/"
    cd "$REPO"
    git init --quiet
    FILL="$(printf 'a%.0s' {1..60})"
}

teardown() { test_isolation_teardown; }

scan() { run bash agency/tools/secrets-scan "$@"; }

@test "secrets-scan: a clean repo passes" {
    echo "hello" > a.txt
    scan
    assert_success
    assert_output_contains "No secrets detected"
}

@test "secrets-scan: full scan finds a GitHub token and does not print it" {
    echo "key = ghp_${FILL:0:36}" > "my file.py"
    scan --verbose
    [ "$status" -eq 1 ]
    assert_output_contains "GITHUB_TOKEN"
    assert_output_contains "my file.py:1"
    [[ "$output" != *"${FILL:0:36}"* ]]
}

@test "secrets-scan: finds fine-grained tokens in documentation" {
    printf 'notes\nToken: github_pat_%s\n' "$FILL${FILL:0:22}" > notes.md
    scan
    [ "$status" -eq 1 ]
    assert_output_contains "GITHUB_FINE_GRAINED_PAT"
    assert_output_contains "notes.md:2"
}

@test "secrets-scan: finds AWS keys, but not the key ID in a presigned URL" {
    local id="AKIA""ABCDEFGHIJKLMNOP"
    echo "https://x.example/i.png?X-Amz-Credential=${id}%2F20260111%2Fus-west-2" > url.json
    scan
    assert_success
    echo "aws_key=$id" > env.sh
    scan
    [ "$status" -eq 1 ]
    assert_output_contains "env.sh:1"
}

@test "secrets-scan: finds private keys" {
    printf -- '-----BEGIN %s-----\n' "OPENSSH PRIVATE KEY" > id
    scan
    [ "$status" -eq 1 ]
    assert_output_contains "PRIVATE_KEY"
}

@test "secrets-scan: password examples in documentation are not flagged, in code they are" {
    local word=password
    echo "$word = 'correct-horse'" > guide.md
    scan
    assert_success
    cp guide.md conf.py
    scan
    [ "$status" -eq 1 ]
    assert_output_contains "conf.py:1"
}

@test "secrets-scan: --staged looks only at staged files" {
    echo "key = ghp_${FILL:0:36}" > a.py
    scan --staged
    assert_success
    git add a.py
    scan --staged
    [ "$status" -eq 1 ]
    assert_output_contains "a.py:1"
}

@test "secrets-scan: git-ignored files are skipped" {
    echo "local.env" > .gitignore
    echo "key = ghp_${FILL:0:36}" > local.env
    scan
    assert_success
}
