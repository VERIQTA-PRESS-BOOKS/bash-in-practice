#!/usr/bin/env bash

# Bash in Practice
# Project 05 — Logging library validation

test_dir=$(
    cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")" &&
    pwd -P
) || exit 1

project_dir=$(dirname -- "$test_dir")

workspace=$(mktemp -d "$test_dir/logger-test.XXXXXXXX") ||
    exit 1

source "$project_dir/lib/logger.sh" || exit 1

passed=0
failed=0

# Record the outcome of an individual test.

run_test() {
    local description=$1
    shift

    if (
        "$@"
    ) > "$workspace/test-$((passed + failed + 1)).out" 2>&1; then

        printf 'PASS: %s\n' "$description"
        passed=$((passed + 1))

    else

        printf 'FAIL: %s\n' "$description"
        failed=$((failed + 1))

    fi
}

# Test 01 — Successful initialization.

test_initialization() {
    log_init test-app INFO || return 1
    log_close
}

# Test 02 — Invalid logging severity.

test_invalid_level() {
    local result

    log_init test-app UNKNOWN
    result=$?

    [[ $result == 2 ]]
}

# Test 03 — Invalid application identifier.

test_invalid_application() {
    local result

    log_init "invalid application" INFO
    result=$?

    [[ $result == 2 ]]
}

# Test 04 — Logging before initialization.

test_uninitialized_logging() {
    local result

    log_info "Unexpected message"
    result=$?

    [[ $result == 2 ]]
}

# Test 05 — Severity filtering.

test_filtering() {
    local logfile="$workspace/filtering.log"

    log_init test-app WARN "$logfile" || return 1

    log_debug "Debug event" || return 1
    log_info "Information event" || return 1
    log_warn "Warning event" || return 1
    log_error "Error event" || return 1

    log_close || return 1

    [[ $(wc -l < "$logfile") == 2 ]] || return 1

    grep -q 'level=WARN ' "$logfile" || return 1
    grep -q 'level=ERROR ' "$logfile" || return 1

    if grep -Eq 'level=(DEBUG|INFO) ' "$logfile"; then
        return 1
    else
        [[ $? == 1 ]]
    fi
}

# Test 06 — Standard stream routing.

test_stream_routing() {
    log_init test-app DEBUG || return 1

    {
        log_debug "Debug event" || return 1
        log_info "Information event" || return 1
        log_warn "Warning event" || return 1
        log_error "Error event" || return 1

    } > "$workspace/stdout.txt" \
      2> "$workspace/stderr.txt"

    log_close || return 1

    [[ $(wc -l < "$workspace/stdout.txt") == 2 ]] ||
        return 1

    [[ $(wc -l < "$workspace/stderr.txt") == 2 ]] ||
        return 1

    grep -q 'level=DEBUG ' "$workspace/stdout.txt" ||
        return 1

    grep -q 'level=INFO ' "$workspace/stdout.txt" ||
        return 1

    grep -q 'level=WARN ' "$workspace/stderr.txt" ||
        return 1

    grep -q 'level=ERROR ' "$workspace/stderr.txt"
}

# Test 07 — Persistent append behavior.

test_append_behavior() {
    local logfile="$workspace/append.log"

    printf 'existing record\n' > "$logfile" ||
        return 1

    log_init test-app INFO "$logfile" || return 1

    log_info "New record" || return 1

    log_close || return 1

    [[ $(wc -l < "$logfile") == 2 ]] || return 1

    grep -Fxq 'existing record' "$logfile"
}

# Test 08 — Multiline message escaping.

test_multiline_message() {
    local logfile="$workspace/multiline.log"

    log_init test-app INFO "$logfile" || return 1

    log_info $'first line\nsecond line' || return 1

    log_close || return 1

    [[ $(wc -l < "$logfile") == 1 ]] || return 1

    grep -Fq '\n' "$logfile"
}

# Test 09 — Invalid message argument count.

test_message_arguments() {
    local result

    log_init test-app INFO || return 1

    log_info
    result=$?

    [[ $result == 2 ]] || return 1

    log_info "first" "second"
    result=$?

    [[ $result == 2 ]] || return 1

    log_close
}

# Test 10 — Unavailable logging destination.

test_unavailable_destination() {
    local result

    log_init test-app INFO \
        "$workspace/nonexistent/events.log"

    result=$?

    [[ $result == 1 ]]
}

# Test 11 — Symbolic link rejection.

test_symbolic_link() {
    local result

    printf 'protected data\n' \
        > "$workspace/protected.txt" || return 1

    ln -s protected.txt "$workspace/linked.log" ||
        return 1

    log_init test-app INFO "$workspace/linked.log"
    result=$?

    [[ $result == 1 ]] || return 1

    [[ $(cat "$workspace/protected.txt") == "protected data" ]]
}

# Test 12 — Repeated initialization.

test_reinitialization() {
    local result

    log_init first-app INFO || return 1

    log_init second-app DEBUG
    result=$?

    [[ $result == 2 ]] || return 1

    [[ $_bip_log_application == first-app ]] ||
        return 1

    log_close
}

# Test 13 — Repeated library import.

test_repeated_import() {
    local logfile="$workspace/repeated-import.log"

    log_init test-app INFO "$logfile" || return 1

    log_info "Before import" || return 1

    source "$project_dir/lib/logger.sh" || return 1

    log_info "After import" || return 1

    log_close || return 1

    [[ $(wc -l < "$logfile") == 2 ]]
}

# Test 14 — Persistent descriptor failure.

test_descriptor_failure() {
    local result

    log_init test-app INFO \
        "$workspace/descriptor-failure.log" || return 1

    exec {_bip_log_fd}>&- || return 1

    log_info "Descriptor failure experiment"
    result=$?

    [[ $result == 1 ]]
}

# Test 15 — Closing and reopening the library.

test_close_and_reopen() {
    log_init first-app INFO || return 1

    log_close || return 1

    log_close || return 1

    log_init second-app DEBUG || return 1

    [[ $_bip_log_application == second-app ]] ||
        return 1

    log_close
}

# Test 16 — Timestamp and record structure.

test_record_format() {
    local logfile="$workspace/record-format.log"

    log_init format-test INFO "$logfile" || return 1

    log_info "ready" || return 1

    log_close || return 1

    grep -Eq \
        '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z level=INFO app=format-test pid=[0-9]+ message=ready$' \
        "$logfile"
}

# Test 17 — Caller shell options remain unchanged.

test_shell_options() {
    local before
    local after

    before=$-

    log_init test-app INFO || return 1
    log_info "Shell option experiment" || return 1
    log_close || return 1

    after=$-

    [[ $before == "$after" ]]
}

# Test 18 — Caller working directory remains unchanged.

test_working_directory() {
    local before
    local after

    before=$(pwd -P) || return 1

    log_init test-app INFO || return 1
    log_info "Working directory experiment" || return 1
    log_close || return 1

    after=$(pwd -P) || return 1

    [[ $before == "$after" ]]
}

# Execute the complete test suite.

printf 'BASH LOGGING LIBRARY VALIDATION\n'
printf '===============================\n\n'

run_test "Successful initialization" \
    test_initialization

run_test "Invalid severity rejection" \
    test_invalid_level

run_test "Invalid application rejection" \
    test_invalid_application

run_test "Uninitialized logging rejection" \
    test_uninitialized_logging

run_test "Severity filtering" \
    test_filtering

run_test "Standard stream routing" \
    test_stream_routing

run_test "Persistent append behavior" \
    test_append_behavior

run_test "Multiline message escaping" \
    test_multiline_message

run_test "Message argument validation" \
    test_message_arguments

run_test "Unavailable destination handling" \
    test_unavailable_destination

run_test "Symbolic link rejection" \
    test_symbolic_link

run_test "Repeated initialization rejection" \
    test_reinitialization

run_test "Repeated library import" \
    test_repeated_import

run_test "Persistent descriptor failure" \
    test_descriptor_failure

run_test "Closing and reopening" \
    test_close_and_reopen

run_test "Timestamp and record structure" \
    test_record_format

run_test "Caller shell option preservation" \
    test_shell_options

run_test "Caller working directory preservation" \
    test_working_directory

# Generate the final validation result.

printf '\nPassed: %s\n' "$passed"
printf 'Failed: %s\n' "$failed"
printf 'Evidence directory: %s\n' "$workspace"

if (( failed > 0 )); then
    printf 'VALIDATION FAILED\n'
    exit 1
fi

printf 'VALIDATION PASSED\n'
exit 0
