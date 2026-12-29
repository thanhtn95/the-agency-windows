#!/usr/bin/env bats
#
# secret-keyring — the default secrets provider.
#
# On Windows this uses the real Data Protection API with the records in a temp
# HOME. Elsewhere, stand-ins for `security` and `secret-tool` keep the tests
# away from the user's real keyring.

load 'test_helper'

setup() {
    test_isolation_setup
    REPO="${BATS_TEST_TMPDIR}/repo"
    mkdir -p "$REPO/agency/config" "${BATS_TEST_TMPDIR}/bin" "${BATS_TEST_TMPDIR}/keys"
    printf 'project:\n  name: "demo app"\n\nsecrets:\n  provider: "keyring"\n' > "$REPO/agency/config/agency.yaml"
    git init --quiet "$REPO"
    cd "$REPO"
    unset CLAUDE_PROJECT_DIR
    export HOME="${BATS_TEST_TMPDIR}/home" KEYS="${BATS_TEST_TMPDIR}/keys"
    mkdir -p "$HOME"

    cat > "${BATS_TEST_TMPDIR}/bin/secret-tool" <<'SH'
#!/bin/bash
cmd=$1; for name; do :; done
case $cmd in store) cat > "$KEYS/$name" ;; lookup) cat "$KEYS/$name" ;; clear) rm "$KEYS/$name" ;; esac
SH
    cat > "${BATS_TEST_TMPDIR}/bin/security" <<'SH'
#!/bin/bash
if [[ $1 == -i ]]; then
    read -r line; eval "set -- $line"; printf '%s' "$8" > "$KEYS/$6"
else
    [[ $1 == find* ]] && cat "$KEYS/$5" || rm "$KEYS/$5"
fi
SH
    chmod +x "${BATS_TEST_TMPDIR}/bin/"*
    PATH="${BATS_TEST_TMPDIR}/bin:$PATH"
}

teardown() { test_isolation_teardown; }

secret() { run "${TOOLS_DIR}/secret" "$@"; }

@test "secret-keyring: set, get, list and delete" {
    secret set api-key 'p@ss "quoted" \$HOME é'
    assert_success
    [[ "$output" != *'p@ss'* ]]
    secret get api-key
    assert_success
    [ "$output" = 'p@ss "quoted" \$HOME é' ]
    secret list
    assert_output_contains "api-key"
    secret delete api-key
    assert_success
    secret get api-key
    assert_failure
    assert_output_contains "not found"
}

@test "secret-keyring: reads multi-line values from a pipe" {
    printf 'line one\nline two\n' > key.pem
    run bash -c '"$1/secret" set tls-key < key.pem' _ "${TOOLS_DIR}"
    assert_success
    secret get tls-key
    [ "${lines[0]}" = "line one" ]
    [ "${lines[1]}" = "line two" ]
}

@test "secret-keyring: the value is never stored as plain text in the record" {
    secret set api-key plain-value-123
    assert_success
    run grep -r "plain-value-123" "$HOME"
    assert_failure
    run grep -r "$(printf plain-value-123 | base64)" "$HOME"
    assert_failure
}

@test "secret-keyring: rotate replaces an existing value and refuses a missing one" {
    run bash -c 'printf new | "$1/secret" rotate api-key' _ "${TOOLS_DIR}"
    assert_failure
    secret set api-key old
    run bash -c 'printf new | "$1/secret" rotate api-key' _ "${TOOLS_DIR}"
    assert_success
    secret get api-key
    [ "$output" = "new" ]
}

@test "secret-keyring: projects do not see each other's secrets" {
    secret set api-key one
    sed -i.bak 's/demo app/other/' agency/config/agency.yaml
    secret get api-key
    assert_failure
}

@test "secret-keyring: rejects names that could leave the store, and empty values" {
    secret set ../evil x
    assert_failure
    assert_output_contains "Invalid secret name"
    secret set api-key ""
    assert_failure
    assert_output_contains "empty"
}

@test "secret-keyring: is the default when no provider is configured" {
    printf 'project:\n  name: "demo"\n' > agency/config/agency.yaml
    secret --version
    assert_output_contains "secret-keyring"
}
