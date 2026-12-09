#!/usr/bin/env bash

# Bash in Practice — Project 04
# Automated batch processing validation

set -o pipefail

export LC_ALL=C

if ! project=$(pwd -P); then
    exit 1
fi

if [[ ! -x "$project/batch-processor.sh" ||
      ! -x "$project/fixtures/create-fixtures.sh" ]]; then

    printf 'Run this test from the project directory\n' >&2
    exit 1
fi

if ! workspace=$(mktemp -d \
    "$project/tests/batch-test.XXXXXXXX"); then

    exit 1
fi

passed=0
failed=0

printf 'BATCH PROCESSOR VALIDATION\n'
printf '==========================\n\n'

# Prepare an independent workspace.

if ! mkdir -p "$workspace"/{incoming,processed,rejected,logs}; then
    exit 1
fi

if ! "$project/fixtures/create-fixtures.sh" \
    "$workspace/incoming" > /dev/null; then

    exit 1
fi

# Test 01: Initial batch.

output=$(BATCH_ROOT="$workspace" \
    "$project/batch-processor.sh" 2>&1)

result=$?

if (( result == 1 )) &&
   [[ $output == *"SUMMARY seen=9 processed=4 rejected=2 skipped=3 conflicts=0 failed=0"* ]]; then

    printf 'PASS: Initial batch\n'
    passed=$((passed + 1))

else

    printf 'FAIL: Initial batch\n%s\n' "$output"
    failed=$((failed + 1))

fi

# Test 02: Valid destination contents.

content_ok=1

for name in \
    "api gateway.log" \
    database-01.log \
    web-01.log \
    "worker[01].log"
do
    if ! cmp -s -- \
        "$workspace/incoming/$name" \
        "$workspace/processed/$name"; then

        content_ok=0
    fi
done

if (( content_ok == 1 )); then

    printf 'PASS: Valid destination contents\n'
    passed=$((passed + 1))

else

    printf 'FAIL: Valid destination contents\n'
    failed=$((failed + 1))

fi

# Test 03: Rejected destination contents.

content_ok=1

for name in empty.log invalid-header.log
do
    if ! cmp -s -- \
        "$workspace/incoming/$name" \
        "$workspace/rejected/$name"; then

        content_ok=0
    fi
done

if (( content_ok == 1 )); then

    printf 'PASS: Rejected destination contents\n'
    passed=$((passed + 1))

else

    printf 'FAIL: Rejected destination contents\n'
    failed=$((failed + 1))

fi

# Test 04: Repeat execution.

output=$(BATCH_ROOT="$workspace" \
    "$project/batch-processor.sh" 2>&1)

result=$?

if (( result == 0 )) &&
   [[ $output == *"SUMMARY seen=9 processed=0 rejected=0 skipped=9 conflicts=0 failed=0"* ]]; then

    printf 'PASS: Repeat execution\n'
    passed=$((passed + 1))

else

    printf 'FAIL: Repeat execution\n%s\n' "$output"
    failed=$((failed + 1))

fi

# Test 05: Destination conflict.

printf 'STATUS_UPDATE=changed\n' \
    >> "$workspace/incoming/web-01.log"

output=$(BATCH_ROOT="$workspace" \
    "$project/batch-processor.sh" 2>&1)

result=$?

if (( result == 2 )) &&
   [[ $output == *"outcome=CONFLICT reason=different-content"* ]] &&
   [[ $output == *"conflicts=1 failed=0"* ]]; then

    printf 'PASS: Destination conflict\n'
    passed=$((passed + 1))

else

    printf 'FAIL: Destination conflict\n%s\n' "$output"
    failed=$((failed + 1))

fi

# Test 06: Existing destination preservation.

grep -q 'STATUS_UPDATE=changed' \
    "$workspace/processed/web-01.log"

result=$?

if (( result == 1 )); then

    printf 'PASS: Existing destination preserved\n'
    passed=$((passed + 1))

else

    printf 'FAIL: Existing destination preserved\n'
    failed=$((failed + 1))

fi

# Test 07: Empty batch.

if ! mkdir -p \
    "$workspace/empty"/{incoming,processed,rejected,logs}; then

    exit 1
fi

output=$(BATCH_ROOT="$workspace/empty" \
    "$project/batch-processor.sh" 2>&1)

result=$?

if (( result == 0 )) &&
   [[ $output == *"SUMMARY seen=0 processed=0 rejected=0 skipped=0 conflicts=0 failed=0"* ]]; then

    printf 'PASS: Empty batch\n'
    passed=$((passed + 1))

else

    printf 'FAIL: Empty batch\n%s\n' "$output"
    failed=$((failed + 1))

fi

# Test 08: Initialization failure.

output=$(BATCH_ROOT="$workspace/nonexistent" \
    "$project/batch-processor.sh" 2>&1)

result=$?

if (( result == 3 )); then

    printf 'PASS: Initialization failure\n'
    passed=$((passed + 1))

else

    printf 'FAIL: Initialization failure\n%s\n' "$output"
    failed=$((failed + 1))

fi

# Test 09: Event history.

if records=$(wc -l < \
    "$workspace/logs/batch-processing.log") &&
   (( records == 27 )); then

    printf 'PASS: Event history\n'
    passed=$((passed + 1))

else

    printf 'FAIL: Event history\n'
    failed=$((failed + 1))

fi

# Test 10: Temporary file cleanup.

temporary_files=$(find \
    "$workspace/processed" \
    "$workspace/rejected" \
    -maxdepth 1 -name '.batch.*' -print)

result=$?

if (( result == 0 )) &&
   [[ -z $temporary_files ]]; then

    printf 'PASS: Temporary file cleanup\n'
    passed=$((passed + 1))

else

    printf 'FAIL: Temporary file cleanup\n'
    failed=$((failed + 1))

fi

# Report validation results.

printf '\nPassed: %s\n' "$passed"
printf 'Failed: %s\n' "$failed"

printf 'Evidence directory: %s\n' "$workspace"

if (( failed > 0 )); then

    printf 'VALIDATION FAILED\n'
    exit 1

else

    printf 'VALIDATION PASSED\n'
    exit 0

fi
