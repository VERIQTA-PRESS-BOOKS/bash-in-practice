#!/usr/bin/env bash

set -uo pipefail

ROOT=$(
    cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." &&
    pwd -P
) || exit 1

WORKSPACE=$(mktemp -d) || exit 1

export DEPLOY_RUNTIME="$WORKSPACE/runtime"
export DEPLOY_REPORTS="$WORKSPACE/reports"
export DEPLOY_POLICY="$WORKSPACE/policy.json"

CTL="$ROOT/bin/deployctl"

passed=0
failed=0

cleanup() {

    "$CTL" stop >/dev/null 2>&1 || true

    printf 'Test evidence: %s\n' "$WORKSPACE"
}

trap cleanup EXIT

jq \
    --argjson port "${TEST_PORT:-18090}" '
    .port = $port
    | .verification_attempts = 5
    | .required_consecutive_successes = 2
' "$ROOT/config/deployment.json" \
    > "$DEPLOY_POLICY" || exit 1

run_case() {

    local description=$1
    local expected=$2
    local actual

    shift 2

    "$@" \
        > "$WORKSPACE/last.stdout" \
        2> "$WORKSPACE/last.stderr"

    actual=$?

    if (( actual == expected )); then

        printf 'PASS: %s\n' "$description"

        ((passed += 1))

    else

        printf 'FAIL: %s (expected %s, received %s)\n' \
            "$description" "$expected" "$actual"

        cat "$WORKSPACE/last.stderr" >&2

        ((failed += 1))
    fi
}

deploy_fixture() {

    local version=$1
    local archive="$ROOT/artifacts/release-$version.tar.gz"

    "$CTL" deploy \
        "$archive" \
        "$(cat "$archive.sha256")"
}

assert_active() {

    local expected=$1
    local actual

    actual=$(readlink "$DEPLOY_RUNTIME/current") ||
        return 1

    [[ $actual == "releases/$expected" ]]
}

assert_no_transaction() {
    [[ ! -e "$DEPLOY_RUNTIME/state/transaction.json" ]]
}

assert_http_version() {

    local expected=$1
    local port

    port=$(jq -r '.port' "$DEPLOY_POLICY") ||
        return 1

    curl \
        --disable \
        --noproxy '*' \
        -fsS \
        --max-time 3 \
        "http://127.0.0.1:$port/api/version" |
        jq -e \
            --arg version "$expected" \
            '.version == $version'
}

run_case "Help command" 0 "$CTL" --help

run_case "Version command" 0 "$CTL" --version

run_case "Unknown command" 2 "$CTL" unknown

run_case "Missing deployment arguments" 2 \
    "$CTL" deploy

run_case "Initial deployment" 0 \
    deploy_fixture 2.0.0

run_case "Initial active pointer" 0 \
    assert_active 2.0.0

run_case "Initial HTTP version" 0 \
    assert_http_version 2.0.0

run_case "Initial transaction cleared" 0 \
    assert_no_transaction

run_case "Healthy update" 0 \
    deploy_fixture 2.1.0

run_case "Updated active pointer" 0 \
    assert_active 2.1.0

run_case "Updated HTTP version" 0 \
    assert_http_version 2.1.0

run_case "Readiness failure triggers rollback" 5 \
    deploy_fixture 2.2.0

run_case "Readiness recovery pointer" 0 \
    assert_active 2.1.0

run_case "Readiness recovery HTTP version" 0 \
    assert_http_version 2.1.0

run_case "Wrong version triggers rollback" 5 \
    deploy_fixture 2.3.0

run_case "Functional failure triggers rollback" 5 \
    deploy_fixture 2.4.0

run_case "Startup failure triggers rollback" 5 \
    deploy_fixture 2.5.0

run_case "Recovery remains on healthy release" 0 \
    assert_active 2.1.0

run_case "Recovery transaction cleared" 0 \
    assert_no_transaction

run_case "Duplicate release rejected" 1 \
    deploy_fixture 2.1.0

run_case "Missing artifact rejected" 3 \
    "$CTL" deploy "$WORKSPACE/missing.tar.gz" \
    "$(printf '%064d' 0)"

run_case "Invalid digest rejected" 2 \
    "$CTL" deploy \
    "$ROOT/artifacts/release-2.1.0.tar.gz" \
    invalid-digest

run_case "Checksum mismatch rejected" 1 \
    "$CTL" deploy \
    "$ROOT/artifacts/release-2.1.0.tar.gz" \
    "$(printf '%064d' 0)"

run_case "Manual rollback" 0 \
    "$CTL" rollback

run_case "Manual rollback pointer" 0 \
    assert_active 2.0.0

run_case "Manual rollback HTTP verification" 0 \
    assert_http_version 2.0.0

run_case "Independent verification" 0 \
    "$CTL" verify

run_case "Deployment history" 0 \
    "$CTL" history

run_case "Controlled application shutdown" 0 \
    "$CTL" stop

run_case "Stopped application fails verification" 1 \
    "$CTL" verify

printf '\nPassed: %s\nFailed: %s\n' \
    "$passed" "$failed"

(( failed == 0 ))
