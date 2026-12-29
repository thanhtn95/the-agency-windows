#!/usr/bin/env bats
#
# version-bump: asking for help or the current version must not write files.

load 'test_helper'

setup() {
    export BATS_TEST_TMPDIR="$(mktemp -d)"
    test_isolation_setup
    PROJ="${BATS_TEST_TMPDIR}/proj"
    mkdir -p "$PROJ/agency/tools/lib"
    cp "${REPO_ROOT}/agency/tools/version-bump" "$PROJ/agency/tools/"
    cp "${REPO_ROOT}/agency/tools/lib/_log-helper" "${REPO_ROOT}/agency/tools/lib/_colors" "$PROJ/agency/tools/lib/"
    cd "$PROJ"
}

@test "version-bump: --help shows usage and creates no VERSION file" {
    run ./agency/tools/version-bump --help
    assert_success
    assert_output_contains "Usage:"
    [ ! -e VERSION ]

    run ./agency/tools/version-bump --verbose --help
    assert_success
    [ ! -e VERSION ]
}

@test "version-bump: --show does not create or change VERSION" {
    run ./agency/tools/version-bump --show
    assert_failure
    assert_output_contains "No VERSION file"
    [ ! -e VERSION ]

    echo "2026-01-09-000042" > VERSION
    run ./agency/tools/version-bump --show
    assert_success
    assert_output_contains "2026-01-09-000042"
    [ "$(cat VERSION)" = "2026-01-09-000042" ]
}

@test "version-bump: an unknown option is an error, not a bump" {
    echo "2026-01-09-000042" > VERSION
    run ./agency/tools/version-bump --hlep
    assert_failure
    assert_output_contains "Unknown option"
    [ "$(cat VERSION)" = "2026-01-09-000042" ]
}

@test "version-bump: with no options it increments the build number" {
    echo "2026-01-09-000042" > VERSION
    run ./agency/tools/version-bump
    assert_success
    [ "$(cat VERSION)" = "$(date +%Y-%m-%d)-000043" ]
}
