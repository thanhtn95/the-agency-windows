#!/usr/bin/env bats
#
# designsystem-validate — the check that designsystem-add and figma-extract
# tell you to run; and designsystem-add working from the template that ships.
#

load 'test_helper'

setup() {
    test_isolation_setup
    mkdir -p "${BATS_TEST_TMPDIR}/p/agency/tools/lib" "${BATS_TEST_TMPDIR}/p/agency/templates"
    cd "${BATS_TEST_TMPDIR}/p"
    cp "${TOOLS_DIR}"/designsystem-* agency/tools/
    cp "${TOOLS_DIR}/lib/_colors" agency/tools/lib/
    cp -r "${REPO_ROOT}/agency/templates/design-system" agency/templates/
}

teardown() { test_isolation_teardown; }

@test "designsystem-validate: a new design system is reported as unfilled" {
    run ./agency/tools/designsystem-add acme 001
    assert_success
    run ./agency/tools/designsystem-validate agency/knowledge/design-systems/acme-001
    [ "$status" -eq 1 ]
    assert_output_contains "UNFILLED  colors.md"
}

@test "designsystem-validate: reports missing files, and passes a complete one" {
    mkdir ds
    echo "Primary #112233" > ds/colors.md
    echo "Inter" > ds/typography.md
    echo "4px" > ds/spacing.md
    run ./agency/tools/designsystem-validate ds
    [ "$status" -eq 1 ]
    assert_output_contains "MISSING   INDEX.md"
    echo "# Acme" > ds/INDEX.md
    run ./agency/tools/designsystem-validate ds
    assert_success
    run ./agency/tools/designsystem-validate nowhere
    [ "$status" -eq 2 ]
}
