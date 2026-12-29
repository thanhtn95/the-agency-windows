#!/usr/bin/env bats
#
# A project straight out of `agency init` must be able to pass the pull request
# gate, and must be stopped when the code changes after the receipt was signed.

load 'test_helper'

setup() {
    export BATS_TEST_TMPDIR="$(mktemp -d)"
    test_isolation_setup
    PROJ="${BATS_TEST_TMPDIR}/shop"
    mkdir -p "$PROJ" "${BATS_TEST_TMPDIR}/bin"
    printf '#!/bin/bash\necho "gh $*"\n' > "${BATS_TEST_TMPDIR}/bin/gh"
    chmod +x "${BATS_TEST_TMPDIR}/bin/gh"
    export PATH="${BATS_TEST_TMPDIR}/bin:$PATH"

    git init --quiet --bare --initial-branch=main "${BATS_TEST_TMPDIR}/origin.git"
    cd "$PROJ"
    git init --quiet --initial-branch=main
    git config user.name Test
    git config user.email test@test.invalid
    AGENCY_SOURCE="$REPO_ROOT" "$REPO_ROOT/agency/tools/agency" init --principal lan > /dev/null
    git add -A
    git commit --quiet --no-verify --allow-empty -m "init"
    git remote add origin "${BATS_TEST_TMPDIR}/origin.git"
    git push --quiet --no-verify origin main
    git checkout --quiet -b cart
    echo "exports.total = 1" > cart.js
    sed -i.bak 's/"agency_version": "[^"]*"/"agency_version": "99.1"/' agency/config/manifest.json
    rm -f agency/config/manifest.json.bak
}

# sign [base]
sign() {
    local hash base="${1:-origin/main}"
    hash=$(./agency/tools/diff-hash --base "$base" --working --json | sed 's/.*"full_hash":"//; s/".*//')
    ./agency/tools/receipt-sign --type qgr --boundary pr-prep --org shop --principal lan \
        --agent cart --workstream shop --project cart --diff-base "$base" \
        --hash-a "$hash" --hash-b "$hash" --hash-c "$hash" --hash-d "$hash" --hash-e "$hash" > /dev/null
}

@test "new project: a signed, version-bumped branch passes the pull request gate" {
    sign
    git add -A
    git commit --quiet --no-verify -m "cart"
    run ./agency/tools/pr-create --title t --body b
    assert_success
    assert_output_contains "Receipt verified"
    assert_output_contains "gh pr create"
}

@test "new project: code changed after signing is blocked" {
    sign
    echo "exports.total = 2" > cart.js
    git add -A
    git commit --quiet --no-verify -m "sneaky"
    run ./agency/tools/pr-create --title t --body b
    assert_failure
    assert_output_contains "does not match current code"
    [[ "$output" != *"gh pr create"* ]]
}

@test "new project: a branch without a receipt is blocked" {
    git add -A
    git commit --quiet --no-verify -m "cart"
    run ./agency/tools/pr-create --title t --body b
    assert_failure
    assert_output_contains "No receipt found"
}

@test "receipt: stays valid when the local base branch or HEAD moves" {
    local base
    for base in main HEAD; do
        rm -rf agency/workstreams/shop/qgr
        echo "exports.base = '$base'" > cart.js
        sign "$base"
        git add -A
        git commit --quiet --no-verify -m "cart $base"
        # Another agent's work lands on main
        git checkout --quiet main
        echo "$base" > other.txt
        git add other.txt
        git commit --quiet --no-verify -m "other $base"
        git checkout --quiet cart
        run ./agency/tools/receipt-verify --workstream shop --project cart
        assert_success
    done
}

@test "commit: says whether a quality-gate receipt covers the code" {
    git config user.name "Lan"
    sign
    run ./agency/tools/git-safe-commit "feat: cart" --no-work-item --all
    assert_success
    assert_output_contains "Covered by a quality-gate receipt"

    echo "exports.total = 2" > cart.js
    run ./agency/tools/receipt-verify --latest --working
    assert_failure
    run ./agency/tools/git-safe-commit "feat: more" --no-work-item --all
    assert_success
    assert_output_contains "no quality-gate receipt covers this code"

    # Documents need no code receipt
    echo "notes" > notes.md
    run ./agency/tools/git-safe-commit "misc: notes" --no-work-item --all
    assert_success
    [[ "$output" != *"quality-gate receipt"* ]]
}

DOC=agency/workstreams/shop/pvr.md

sign_doc() {
    local hash
    hash=$(./agency/tools/diff-hash --file "$DOC" --json | sed 's/.*"full_hash":"//; s/".*//')
    ./agency/tools/receipt-sign --type rgr --boundary pvr --org shop --principal lan \
        --agent cart --workstream shop --project pvr --artifact "$DOC" \
        --hash-a "$hash" --hash-b "$hash" --hash-c "$hash" --hash-d "$hash" --hash-e "${1:-$hash}"
}

@test "document receipt: verifies its document, whatever the line endings" {
    mkdir -p "$(dirname "$DOC")"
    printf '# PVR\nreviewed\n' > "$DOC"
    sign_doc
    git add -A
    git commit --quiet --no-verify -m "pvr"
    run ./agency/tools/receipt-verify --workstream shop --project pvr
    assert_success
    printf '# PVR\r\nreviewed\r\n' > "$DOC"
    run ./agency/tools/receipt-verify --file agency/workstreams/shop/rgr/*.md --working
    assert_success

    printf '# PVR\nchanged\n' > "$DOC"
    git add -A
    git commit --quiet --no-verify -m "changed"
    run ./agency/tools/receipt-verify --file agency/workstreams/shop/rgr/*.md
    assert_failure
    assert_output_contains "document changed after its review"
}

@test "document receipt: must name its document and carry its hash" {
    mkdir -p "$(dirname "$DOC")"
    echo "# PVR" > "$DOC"
    run sign_doc 1234567
    assert_failure
    assert_output_contains "is not the hash of"
    run ./agency/tools/receipt-sign --type rgr --boundary pvr --org shop --principal lan \
        --agent cart --workstream shop --project pvr \
        --hash-a a --hash-b b --hash-c c --hash-d d --hash-e e
    assert_failure
    assert_output_contains "needs --artifact"
}

@test "pull request: a document receipt newer than the code receipt does not block it" {
    mkdir -p "$(dirname "$DOC")"
    echo "# PVR" > "$DOC"
    sign
    sleep 1
    sign_doc
    git add -A
    git commit --quiet --no-verify -m "cart and pvr"
    run ./agency/tools/pr-create --title t --body b
    assert_success
    assert_output_contains "Reviewed document unchanged: $DOC"
    assert_output_contains "gh pr create"
}

@test "pull request: a document changed after its review blocks it" {
    mkdir -p "$(dirname "$DOC")"
    echo "# PVR" > "$DOC"
    sign_doc
    echo "# PVR, changed" > "$DOC"
    sign
    git add -A
    git commit --quiet --no-verify -m "cart and pvr"
    run ./agency/tools/pr-create --title t --body b
    assert_failure
    assert_output_contains "$DOC changed after its review"
    [[ "$output" != *"gh pr create"* ]]
}
