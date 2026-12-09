#!/usr/bin/env bash

set -o pipefail
umask 077

if (( $# != 3 )); then
    exit 99
fi

PROJECT_ROOT=$1
TEST_FILE=$2
TEST_WORK=$3

readonly PROJECT_ROOT TEST_FILE TEST_WORK

mkdir -p -- "$TEST_WORK/mock-bin" ||
    exit 99

cd -- "$TEST_WORK" ||
    exit 99

export PATH="$TEST_WORK/mock-bin:$PATH"
export LC_ALL=C
export TZ=UTC

source "$PROJECT_ROOT/lib/assertions.sh" ||
    exit 99

source "$PROJECT_ROOT/lib/mocks.sh" ||
    exit 99

skip_test() {
    printf 'SKIP: %s\n' "${1:-No reason supplied}"
    return 77
}

source "$TEST_FILE" ||
    exit 99

if ! declare -F test_main >/dev/null; then
    printf 'Missing test_main function\n' >&2
    exit 99
fi

result=0

finish_test() {
    local incoming=$?
    local teardown_status=0

    trap - EXIT

    if declare -F teardown >/dev/null; then
        teardown
        teardown_status=$?
    fi

    printf 'Assertions: %s\n' "$ASSERTIONS"
    printf 'Assertion failures: %s\n' \
        "$ASSERTION_FAILURES"

    if (( teardown_status != 0 )); then
        printf 'Teardown failed\n' >&2
        exit 99
    fi

    if (( incoming == 99 )); then
        exit 99
    fi

    if (( ASSERTION_FAILURES > 0 )); then
        exit 1
    fi

    if (( incoming == 0 && ASSERTIONS == 0 )); then
        printf 'No assertions were executed\n' >&2
        exit 99
    fi

    exit "$incoming"
}

trap finish_test EXIT

if declare -F setup >/dev/null; then
    setup
    result=$?

    if (( result != 0 )); then
        printf 'Setup failed\n' >&2
        exit 99
    fi
fi

test_main
result=$?

exit "$result"
