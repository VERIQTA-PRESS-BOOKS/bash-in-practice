#!/usr/bin/env bash

# Project 03 — Foundational monitoring validation

passed=0
failed=0

test_log=tests/automated-monitor.log

printf '%s\n' 'DISK MONITOR VALIDATION'
printf '%s\n\n' '======================='

# Test 01: Normal utilization

output=$(MONITOR_FIXTURE=fixtures/usage-ok.txt \
    MONITOR_LOG="$test_log" \
    ./disk-monitor.sh 2>&1)

result=$?

if (( result == 0 )) &&
    [[ "$output" == *"state=OK"* ]]; then

    printf 'PASS: Normal utilization\n'
    passed=$((passed + 1))

else

    printf 'FAIL: Normal utilization\n'
    printf '%s\n' "$output"
    failed=$((failed + 1))

fi

# Test 02: Warning utilization

output=$(MONITOR_FIXTURE=fixtures/usage-warning.txt \
    MONITOR_LOG="$test_log" \
    ./disk-monitor.sh 2>&1)

result=$?

if (( result == 1 )) &&
    [[ "$output" == *"state=WARNING"* ]]; then

    printf 'PASS: Warning utilization\n'
    passed=$((passed + 1))

else

    printf 'FAIL: Warning utilization\n'
    printf '%s\n' "$output"
    failed=$((failed + 1))

fi

# Test 03: Critical utilization

output=$(MONITOR_FIXTURE=fixtures/usage-critical.txt \
    MONITOR_LOG="$test_log" \
    ./disk-monitor.sh 2>&1)

result=$?

if (( result == 2 )) &&
    [[ "$output" == *"state=CRITICAL"* ]]; then

    printf 'PASS: Critical utilization\n'
    passed=$((passed + 1))

else

    printf 'FAIL: Critical utilization\n'
    printf '%s\n' "$output"
    failed=$((failed + 1))

fi

# Test 04: Invalid monitoring data

output=$(MONITOR_FIXTURE=fixtures/usage-invalid.txt \
    MONITOR_LOG="$test_log" \
    ./disk-monitor.sh 2>&1)

result=$?

if (( result == 3 )) &&
    [[ "$output" == *"UNKNOWN:"* ]]; then

    printf 'PASS: Invalid monitoring data\n'
    passed=$((passed + 1))

else

    printf 'FAIL: Invalid monitoring data\n'
    printf '%s\n' "$output"
    failed=$((failed + 1))

fi

# Display validation summary

printf '\nPassed: %s\n' "$passed"
printf 'Failed: %s\n' "$failed"

if (( failed > 0 )); then
    printf 'VALIDATION FAILED\n'
    exit 1
else
    printf 'VALIDATION PASSED\n'
    exit 0
fi
