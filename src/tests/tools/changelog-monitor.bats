#!/usr/bin/env bats
#
# changelog-monitor — backs /changelog-watch
#

load 'test_helper'

@test "changelog-monitor: prints the latest entry of a large changelog, once" {
    test_isolation_setup
    mkdir -p "${BATS_TEST_TMPDIR}/bin" "${BATS_TEST_TMPDIR}/home"
    # Larger than a pipe buffer: a reader that stops early used to end the script.
    { printf '# Changelog\n\n## 2.0\n\n- newest\n\n## 1.0\n\n'; yes -- '- older entry' | head -20000; } > "${BATS_TEST_TMPDIR}/log.md"
    printf '#!/bin/bash\ncat "%s"\n' "${BATS_TEST_TMPDIR}/log.md" > "${BATS_TEST_TMPDIR}/bin/curl"
    chmod +x "${BATS_TEST_TMPDIR}/bin/curl"
    export HOME="${BATS_TEST_TMPDIR}/home" PATH="${BATS_TEST_TMPDIR}/bin:$PATH"

    run timeout 8 "${TOOLS_DIR}/changelog-monitor" --interval 60
    assert_output_contains "- newest"
    assert_output_contains "[/CHANGELOG]"
    [[ "$output" != *"older entry"* ]]

    run timeout 8 "${TOOLS_DIR}/changelog-monitor" --interval 60
    [ -z "$output" ]
    test_isolation_teardown
}
