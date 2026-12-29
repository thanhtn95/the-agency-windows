#!/usr/bin/env bats
#
# figma-diff: takes the screenshot with an installed browser, and never reports
# a finished comparison without one. A stub stands in for the browser.

load 'test_helper'

setup() {
    export BATS_TEST_TMPDIR="$(mktemp -d)"
    test_isolation_setup
    cd "${BATS_TEST_TMPDIR}"
    echo "png" > mockup.png
    cat > browser-stub <<'STUB'
#!/bin/bash
printf '%s\n' "$@" > "${STUB_ARGS}"
[[ "${STUB_WRITES:-yes}" == "yes" ]] || exit 0
for a in "$@"; do
    case "$a" in --screenshot=*) echo "image" > "${a#--screenshot=}" ;; esac
done
STUB
    chmod +x browser-stub
    export STUB_ARGS="${BATS_TEST_TMPDIR}/args.txt"
    export AGENCY_BROWSER="${BATS_TEST_TMPDIR}/browser-stub"
}

@test "figma-diff: saves a screenshot at the requested size" {
    run_tool figma-diff mockup.png "file:///page.html" --viewport=800x600 --output=out
    assert_success
    assert_output_contains "Comparison Complete"
    [ -s out/*/screenshot.png ]
    grep -qx -- '--window-size=800,600' "$STUB_ARGS"
    # Must not touch the browser profile the user has open
    grep -q -- '^--user-data-dir=.' "$STUB_ARGS"
}

@test "figma-diff: fails with manual steps when there is no browser" {
    export AGENCY_BROWSER="${BATS_TEST_TMPDIR}/missing"
    run_tool figma-diff mockup.png "file:///page.html" --output=out
    assert_failure
    assert_output_contains "No browser found"
    assert_output_contains "take the screenshot manually"
    [[ "$output" != *"Comparison Complete"* ]]
}

@test "figma-diff: fails when the browser writes no image" {
    export STUB_WRITES=no
    run_tool figma-diff mockup.png "file:///page.html" --output=out
    assert_failure
    assert_output_contains "did not produce a screenshot"
}

@test "figma-diff: fails when the page cannot be reached, without starting the browser" {
    run_tool figma-diff mockup.png "http://127.0.0.1:9/" --output=out
    assert_failure
    assert_output_contains "URL not accessible"
    [ ! -e "$STUB_ARGS" ]
}

@test "figma-diff: rejects a viewport that is not WIDTHxHEIGHT" {
    run_tool figma-diff mockup.png "file:///page.html" --viewport=wide --output=out
    assert_failure
    assert_output_contains "Invalid viewport"
}
