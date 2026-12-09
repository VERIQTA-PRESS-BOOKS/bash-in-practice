#!/usr/bin/env bash

set -o pipefail
umask 077

PROJECT=$(
    cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")/.." &&
    pwd -P
) || exit 1

APP="$PROJECT/bin/testctl"

WORK=$(mktemp -d) || exit 1

passed=0
failed=0
number=0

trap 'rm -rf -- "$WORK"' EXIT

verify() {
    local description=$1
    local expected=$2
    local observed

    shift 2

    number=$((number + 1))

    "$@" > "$WORK/$number.stdout" \
         2> "$WORK/$number.stderr"

    observed=$?

    if (( observed == expected )); then
        printf 'PASS: %s\n' "$description"
        passed=$((passed + 1))
    else
        printf 'FAIL: %s\n' "$description"

        printf 'Expected %s; observed %s\n' \
            "$expected" "$observed" >&2

        cat "$WORK/$number.stdout"
        cat "$WORK/$number.stderr" >&2

        failed=$((failed + 1))
    fi
}

mkdir -- "$WORK/empty" ||
    exit 1

verify "Help interface" 0 \
    "$APP" --help

verify "Missing command" 2 \
    "$APP"

verify "Unknown command" 2 \
    "$APP" unknown "$PROJECT/tests/cases"

verify "Missing directory" 3 \
    "$APP" run "$WORK/missing"

verify "Empty suite" 2 \
    "$APP" run "$WORK/empty"

verify "Invalid timeout" 2 \
    "$APP" run "$PROJECT/tests/cases" --timeout 0

verify "Excessive timeout" 2 \
    "$APP" run "$PROJECT/tests/cases" --timeout 999

verify "Successful test" 0 \
    "$APP" run "$PROJECT/tests/framework/pass"

verify "Assertion failure" 1 \
    "$APP" run "$PROJECT/tests/framework/fail"

verify "All tests skipped" 4 \
    "$APP" run "$PROJECT/tests/framework/skip"

verify "Setup failure" 4 \
    "$APP" run "$PROJECT/tests/framework/setup-error"

verify "Teardown failure" 4 \
    "$APP" run "$PROJECT/tests/framework/teardown-error"

verify "Execution timeout" 4 \
    "$APP" run "$PROJECT/tests/framework/timeout" --timeout 1

verify "Zero assertions" 4 \
    "$APP" run "$PROJECT/tests/framework/no-assertions"

verify "Missing entry point" 4 \
    "$APP" run "$PROJECT/tests/framework/missing-function"

verify "Unexpected process status" 4 \
    "$APP" run "$PROJECT/tests/framework/unexpected-status"

verify "Mixed result suite" 4 \
    "$APP" run "$PROJECT/tests/framework" --timeout 1

verify "Complete application suite" 0 \
    "$APP" run "$PROJECT/tests/cases" --timeout 15

printf '\nFramework verification\n'
printf 'Passed: %s\n' "$passed"
printf 'Failed: %s\n' "$failed"

(( failed == 0 ))
