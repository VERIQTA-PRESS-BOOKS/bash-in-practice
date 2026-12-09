#!/usr/bin/env bash

set -o pipefail
umask 077

PROJECT=$(
    cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")/.." &&
    pwd -P
) || exit 1

APP="$PROJECT/bin/auditctl"
BASE="$PROJECT/fixtures/baseline"
INVENTORY="$BASE/servers.json"
POLICY="$PROJECT/config/policy.json"

WORK=$(mktemp -d) || exit 1

trap 'rm -rf -- "$WORK"' EXIT

passed=0
failed=0

run_case() {
    local name=$1
    local expected=$2
    local expression=$3

    shift 3

    local observed

    "$APP" "$@" \
        > "$WORK/$name.stdout" \
        2> "$WORK/$name.stderr"

    observed=$?

    if (( observed != expected )); then
        printf 'FAIL: %s — expected %s, received %s\n' \
            "$name" "$expected" "$observed"

        cat "$WORK/$name.stderr" >&2

        failed=$((failed + 1))
        return
    fi

    if [[ -n $expression ]] &&
       ! jq -e "$expression" \
            "$WORK/$name.stdout" >/dev/null
    then
        printf 'FAIL: %s — report assertion failed\n' \
            "$name"

        failed=$((failed + 1))
        return
    fi

    printf 'PASS: %s\n' "$name"

    passed=$((passed + 1))
}

run_case valid_configuration 0 "" \
    validate \
    --inventory "$INVENTORY"

run_case baseline_status 1 '
    .overall == "NONCOMPLIANT" and
    .complete == false and
    .summary.total == 7
' run \
    --inventory "$INVENTORY" \
    --fixture "$BASE" \
    --jobs 3

run_case baseline_summary 1 '
    .summary.collected == 3 and
    .summary.collection_failed == 4 and
    .summary.compliant == 1 and
    .summary.noncompliant == 1 and
    .summary.unknown == 1 and
    .summary.not_evaluated == 4 and
    .summary.incomplete == 5
' run \
    --inventory "$INVENTORY" \
    --fixture "$BASE"

run_case compliant_server 1 '
    any(.servers[];
        .server.id == "app-01" and
        .audit.state == "PASS")
' run \
    --inventory "$INVENTORY" \
    --fixture "$BASE"

run_case memory_violation 1 '
    any(.servers[];
        .server.id == "db-01" and
        any(.audit.findings[];
            .id == "minimum_memory" and
            .state == "FAIL"))
' run \
    --inventory "$INVENTORY" \
    --fixture "$BASE"

run_case capacity_violation 1 '
    any(.servers[];
        .server.id == "db-01" and
        any(.audit.findings[];
            .id == "root_capacity" and
            .state == "FAIL"))
' run \
    --inventory "$INVENTORY" \
    --fixture "$BASE"

run_case ssh_failure 1 '
    any(.servers[];
        .server.id == "unreachable-01" and
        .collection.state == "SSH_FAILED" and
        .audit.state == "NOT_EVALUATED")
' run \
    --inventory "$INVENTORY" \
    --fixture "$BASE"

run_case timeout 1 '
    any(.servers[];
        .server.id == "slow-01" and
        .collection.state == "TIMEOUT")
' run \
    --inventory "$INVENTORY" \
    --fixture "$BASE"

run_case malformed_response 1 '
    any(.servers[];
        .server.id == "malformed-01" and
        .collection.state == "INVALID_RESPONSE" and
        .inventory == null)
' run \
    --inventory "$INVENTORY" \
    --fixture "$BASE"

run_case incomplete_measurements 1 '
    any(.servers[];
        .server.id == "incomplete-01" and
        .audit.state == "UNKNOWN" and
        .audit.complete == false)
' run \
    --inventory "$INVENTORY" \
    --fixture "$BASE"

run_case remote_dependency_failure 1 '
    any(.servers[];
        .server.id == "dependency-01" and
        .collection.state == "REMOTE_FAILED" and
        .collection.exit_status == 10)
' run \
    --inventory "$INVENTORY" \
    --fixture "$BASE"

run_case result_order 1 '
    [.servers[].server.id] == [
        "app-01",
        "db-01",
        "unreachable-01",
        "slow-01",
        "malformed-01",
        "incomplete-01",
        "dependency-01"
    ]
' run \
    --inventory "$INVENTORY" \
    --fixture "$BASE" \
    --jobs 4

run_case summary_consistency 1 '
    .summary.total == (
        .summary.compliant +
        .summary.noncompliant +
        .summary.unknown +
        .summary.not_evaluated
    ) and
    .summary.total == (
        .summary.collected +
        .summary.collection_failed
    )
' run \
    --inventory "$INVENTORY" \
    --fixture "$BASE"

jq '
    .servers |= map(select(.id == "app-01"))
' "$INVENTORY" > "$WORK/app-only.json" ||
    exit 1

run_case single_compliant 0 '
    .overall == "COMPLIANT" and
    .complete == true
' run \
    --inventory "$WORK/app-only.json" \
    --fixture "$BASE"

jq '
    .servers |= map(select(.id == "unreachable-01"))
' "$INVENTORY" > "$WORK/unreachable-only.json" ||
    exit 1

run_case incomplete_only 2 '
    .overall == "INCOMPLETE" and
    .complete == false
' run \
    --inventory "$WORK/unreachable-only.json" \
    --fixture "$BASE"

jq '
    .servers[1].id = .servers[0].id
' "$INVENTORY" > "$WORK/duplicate.json" ||
    exit 1

run_case duplicate_identifier 3 "" \
    validate \
    --inventory "$WORK/duplicate.json"

jq '
    .servers[0].host = "-unsafe"
' "$INVENTORY" > "$WORK/unsafe-host.json" ||
    exit 1

run_case unsafe_hostname 3 "" \
    validate \
    --inventory "$WORK/unsafe-host.json"

jq '
    .servers[0].id = "../outside"
' "$INVENTORY" > "$WORK/unsafe-id.json" ||
    exit 1

run_case unsafe_identifier 3 "" \
    validate \
    --inventory "$WORK/unsafe-id.json"

jq '
    .servers[0].port = 70000
' "$INVENTORY" > "$WORK/invalid-port.json" ||
    exit 1

run_case invalid_port 3 "" \
    validate \
    --inventory "$WORK/invalid-port.json"

jq '
    .minimum_memory_mib = -1
' "$POLICY" > "$WORK/invalid-policy.json" ||
    exit 1

run_case invalid_policy 3 "" \
    validate \
    --inventory "$INVENTORY" \
    --policy "$WORK/invalid-policy.json"

run_case invalid_concurrency 3 "" \
    run \
    --inventory "$INVENTORY" \
    --fixture "$BASE" \
    --jobs 100

run_case duplicate_option 3 "" \
    run \
    --inventory "$INVENTORY" \
    --fixture "$BASE" \
    --jobs 1 \
    --jobs 2

run_case missing_inventory 3 "" \
    validate \
    --inventory "$WORK/nonexistent.json"

run_case missing_fixture_root 3 "" \
    run \
    --inventory "$INVENTORY" \
    --fixture "$WORK/nonexistent"

cp -a "$BASE" "$WORK/boundary" ||
    exit 1

jq '
    .logical_cpus = 1 |
    .memory_mib = 1024 |
    .root_filesystem.usage_percent = 85 |
    .root_filesystem.used_bytes = 85000000000 |
    .root_filesystem.available_bytes = 15000000000
' "$BASE/app-01/response.json" \
    > "$WORK/boundary/app-01/response.json" ||
    exit 1

run_case inclusive_boundaries 0 '
    .overall == "COMPLIANT"
' run \
    --inventory "$WORK/app-only.json" \
    --fixture "$WORK/boundary"

cp -a "$BASE" "$WORK/mixed" ||
    exit 1

jq '
    .memory_mib = 512 |
    .services = null
' "$BASE/app-01/response.json" \
    > "$WORK/mixed/app-01/response.json" ||
    exit 1

run_case mixed_audit 1 '
    .overall == "NONCOMPLIANT" and
    .complete == false and
    .servers[0].audit.state == "FAIL"
' run \
    --inventory "$WORK/app-only.json" \
    --fixture "$WORK/mixed"

cp -a "$BASE" "$WORK/invalid-response" ||
    exit 1

jq '
    .memory_mib = -4096
' "$BASE/app-01/response.json" \
    > "$WORK/invalid-response/app-01/response.json" ||
    exit 1

run_case invalid_numeric_response 2 '
    .servers[0].collection.state ==
        "INVALID_RESPONSE"
' run \
    --inventory "$WORK/app-only.json" \
    --fixture "$WORK/invalid-response"

cp -a "$BASE" "$WORK/internal-error" ||
    exit 1

rm -- "$WORK/internal-error/app-01/status" ||
    exit 1

run_case missing_fixture_resource 4 '
    .overall == "ERROR" and
    .servers[0].collection.state ==
        "INTERNAL_ERROR"
' run \
    --inventory "$WORK/app-only.json" \
    --fixture "$WORK/internal-error"

printf '\nAUDITCTL REGRESSION VALIDATION\n'

printf 'Passed: %s\n' "$passed"
printf 'Failed: %s\n' "$failed"

(( failed == 0 ))
