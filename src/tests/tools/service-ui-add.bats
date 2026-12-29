#!/usr/bin/env bats
#
# service-add, ui-add — scaffolding behind /service-add and /ui-add
#

load 'test_helper'

setup() {
    test_isolation_setup
    REPO="${BATS_TEST_TMPDIR}/repo"
    mkdir -p "$REPO/agency/workstreams/pay" "$REPO/apps/backend/src/prototype"
    git init --quiet "$REPO"
    cd "$REPO"
    REG=apps/backend/src/prototype/prototype.registry.ts
    cat > "$REG" <<'EOF'
import { HelloModule } from './hello/hello.module';

export interface PrototypeEntry { name: string; }

export const PROTOTYPE_REGISTRY: PrototypeEntry[] = [
  { name: 'hello', module: HelloModule, routes: ['GET /greet'] }
];

export const OTHER = [1];
EOF
}

teardown() { test_isolation_teardown; }

@test "service-add: writes the module and registers it" {
    run "${TOOLS_DIR}/service-add" pay-api --workstream pay --description "it's \"new\"" --owner Jo
    assert_success
    [ -f apps/backend/src/prototype/pay-api/pay-api.module.ts ]
    [ -f docs/prototype/pay-api/build-manifest.json ]
    grep -qF "import { PayApiModule } from './pay-api/pay-api.module';" "$REG"
    grep -qF "description: 'it\\'s \"new\"'," "$REG"
    # The entry lands inside the array, after a comma, and nothing else moves.
    run tr -d '\n' < "$REG"
    [[ "$output" == *"routes: ['GET /greet'] },  {    name: 'pay-api',"*"  },];export const OTHER = [1];"* ]]
}

@test "service-add: stops before writing when there is no backend" {
    rm "$REG"
    run "${TOOLS_DIR}/service-add" pay-api --workstream pay
    assert_failure
    assert_output_contains "prototype.registry.ts was not found"
    [ ! -e docs ]
}

@test "service-add: rejects text that could break out of generated code" {
    run "${TOOLS_DIR}/service-add" pay-api --workstream pay --description 'x $(touch pwned)'
    assert_failure
    [ ! -e pwned ]
    run "${TOOLS_DIR}/service-add" pay-api --workstream pay --type ../evil
    assert_failure
    run "${TOOLS_DIR}/service-add" pay-api --workstream ../..
    assert_failure
}

@test "ui-add: writes the app, picks a free port and lists it in topology.yaml" {
    printf 'services:\n  web:\n    ports:\n      - "4100:3000"\n' > docker-compose.dev.yml
    run "${TOOLS_DIR}/ui-add" pay-ui --workstream pay
    assert_success
    grep -q -- "--port 4101" apps/pay-ui/package.json
    grep -qF "basePath: '/pay-ui'" apps/pay-ui/next.config.ts
    grep -q "^  pay-ui:" agency/config/topology.yaml
    # The next app sees the port as taken.
    run "${TOOLS_DIR}/ui-add" pay-admin --workstream pay --base-path /admin/x
    assert_success
    grep -q -- "--port 4102" apps/pay-admin/package.json
    grep -qF "basePath: '/admin/x'" apps/pay-admin/next.config.ts
}

@test "ui-add: adds to the services section and keeps the rest of topology.yaml" {
    mkdir -p agency/config
    printf '# mine\nservices:\n  backend:\n    type: compute\n\nregions:\n  - eu\n' > agency/config/topology.yaml
    run "${TOOLS_DIR}/ui-add" pay-ui --workstream pay
    assert_success
    run cat agency/config/topology.yaml
    [ "${lines[0]}" = "# mine" ]
    [ "${lines[4]}" = "  pay-ui:" ]
    [ "${lines[${#lines[@]}-1]}" = "  - eu" ]
}

@test "service-add, ui-add: --dry-run writes nothing" {
    before="$(find . -path ./.git -prune -o -type f -print | sort | xargs cksum)"
    run "${TOOLS_DIR}/service-add" pay-api --workstream pay --dry-run
    assert_success
    run "${TOOLS_DIR}/ui-add" pay-ui --workstream pay --dry-run
    assert_success
    [ "$before" = "$(find . -path ./.git -prune -o -type f -print | sort | xargs cksum)" ]
}
