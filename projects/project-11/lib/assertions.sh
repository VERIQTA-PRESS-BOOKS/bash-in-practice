#!/usr/bin/env bash

ASSERTIONS=0
ASSERTION_FAILURES=0

assertion_pass() {
    ASSERTIONS=$((ASSERTIONS + 1))
    printf 'ASSERT PASS: %s\n' "$1"
}

assertion_fail() {
    ASSERTIONS=$((ASSERTIONS + 1))
    ASSERTION_FAILURES=$((ASSERTION_FAILURES + 1))

    printf 'ASSERT FAIL: %s\n' "$1" >&2

    return 1
}

assert_equal() {
    local expected=$1
    local actual=$2
    local message=${3:-Values should match}

    if [[ $expected == "$actual" ]]; then
        assertion_pass "$message"
    else
        printf 'Expected: %q\n' "$expected" >&2
        printf 'Observed: %q\n' "$actual" >&2

        assertion_fail "$message"
    fi
}

assert_not_equal() {
    local unexpected=$1
    local actual=$2

    if [[ $unexpected != "$actual" ]]; then
        assertion_pass "Values differ"
    else
        assertion_fail "Values unexpectedly match"
    fi
}

assert_contains() {
    local text=$1
    local expected=$2

    if [[ $text == *"$expected"* ]]; then
        assertion_pass "Expected text found"
    else
        assertion_fail "Expected text not found"
    fi
}

assert_file_exists() {
    if [[ -f $1 ]]; then
        assertion_pass "File exists: $1"
    else
        assertion_fail "File missing: $1"
    fi
}

assert_file_absent() {
    if [[ ! -e $1 && ! -L $1 ]]; then
        assertion_pass "Path absent: $1"
    else
        assertion_fail "Unexpected path: $1"
    fi
}

assert_file_equal() {
    local expected=$1
    local actual=$2

    if cmp -s -- "$expected" "$actual"; then
        assertion_pass "File contents match"
    else
        assertion_fail "File comparison failed"
    fi
}

assert_status() {
    assert_equal "$1" "$RUN_STATUS" \
        "Command exit status"
}

assert_stdout() {
    assert_equal "$1" "$RUN_STDOUT" \
        "Command standard output"
}

assert_stderr_contains() {
    assert_contains "$RUN_STDERR" "$1"
}

run_command() {
    local capture

    capture=$(mktemp -d "$TEST_WORK/capture.XXXXXXXX") ||
        return 99

    "$@" > "$capture/stdout" \
         2> "$capture/stderr"

    RUN_STATUS=$?

    RUN_STDOUT=$(cat -- "$capture/stdout") ||
        return 99

    RUN_STDERR=$(cat -- "$capture/stderr") ||
        return 99

    RUN_STDOUT_FILE="$capture/stdout"
    RUN_STDERR_FILE="$capture/stderr"

    return 0
}
