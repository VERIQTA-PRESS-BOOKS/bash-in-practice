#!/usr/bin/env bash

set -o pipefail
umask 077

ROOT=$(
    cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")/.." &&
    pwd -P
) || exit 1

cd "$ROOT" || exit 1

APP="$ROOT/bin/taskctl"

WORK=$(
    mktemp -d "$ROOT/tests/p09-test.XXXXXXXX"
) || exit 1

passed=0
failed=0
number=0

run_test() {
    local description=$1
    local function_name=$2

    number=$((number + 1))

    if (
        "$function_name"
    ) > "$WORK/test-$number.stdout" \
      2> "$WORK/test-$number.stderr"
    then
        printf 'PASS: %s\n' "$description"
        passed=$((passed + 1))
    else
        printf 'FAIL: %s\n' "$description"
        failed=$((failed + 1))
    fi
}

expect_status() {
    local expected=$1
    local actual

    shift

    "$@"
    actual=$?

    if (( actual != expected )); then
        printf 'Expected %s; observed %s\n' \
            "$expected" "$actual" >&2

        return 1
    fi
}

execute_run() {
    local expected=$1
    local manifest=$2
    local status

    shift 2

    RUN=$(
        "$APP" run "$manifest" \
            --output "$WORK/runs" \
            "$@"
    )

    status=$?

    (( status == expected )) ||
        return 1

    [[ -f $RUN/report.json ]]
}

assert_report() {
    jq -e "$1" "$RUN/report.json" >/dev/null
}

test_help() {
    expect_status 0 "$APP" --help
}

test_missing_command() {
    expect_status 2 "$APP"
}

test_unknown_command() {
    expect_status 2 "$APP" unknown
}

test_valid_manifest() {
    expect_status 0 \
        "$APP" validate fixtures/normal.json
}

test_missing_manifest() {
    expect_status 3 \
        "$APP" validate "$WORK/missing.json"
}

test_duplicate_ids() {
    jq '.tasks += [.tasks[0]]' \
        fixtures/normal.json \
        > "$WORK/duplicate.json" ||
        return 1

    expect_status 2 \
        "$APP" validate "$WORK/duplicate.json"
}

test_invalid_id() {
    jq '.tasks[0].id = "../outside"' \
        fixtures/normal.json \
        > "$WORK/invalid-id.json" ||
        return 1

    expect_status 2 \
        "$APP" validate "$WORK/invalid-id.json"
}

test_empty_command() {
    jq '.tasks[0].command = []' \
        fixtures/normal.json \
        > "$WORK/empty-command.json" ||
        return 1

    expect_status 2 \
        "$APP" validate "$WORK/empty-command.json"
}

test_invalid_timeout() {
    jq '.tasks[0].timeout_seconds = 0' \
        fixtures/normal.json \
        > "$WORK/invalid-timeout.json" ||
        return 1

    expect_status 2 \
        "$APP" validate "$WORK/invalid-timeout.json"
}

test_invalid_jobs() {
    expect_status 2 \
        "$APP" run fixtures/normal.json --jobs 0 ||
        return 1

    expect_status 2 \
        "$APP" run fixtures/normal.json --jobs 65
}

test_invalid_policy() {
    expect_status 2 \
        "$APP" run fixtures/normal.json \
        --policy unknown
}

test_normal_execution() {
    execute_run 0 fixtures/normal.json --jobs 3 ||
        return 1

    assert_report '
        .summary.total == 6 and
        .summary.succeeded == 6 and
        .peak_active_tasks == 3
    '
}

test_sequential_execution() {
    execute_run 0 fixtures/normal.json --jobs 1 ||
        return 1

    assert_report '
        .summary.succeeded == 6 and
        .peak_active_tasks == 1
    '
}

test_continue_policy() {
    execute_run 1 fixtures/mixed.json \
        --jobs 2 --policy continue ||
        return 1

    assert_report '
        .summary.succeeded == 3 and
        .summary.failed == 1 and
        .summary.skipped == 0
    '
}

test_fail_fast() {
    execute_run 1 fixtures/mixed.json \
        --jobs 1 --policy fail-fast ||
        return 1

    assert_report '
        .summary.succeeded == 1 and
        .summary.failed == 1 and
        .summary.skipped == 2
    '
}

test_task_exit_status() {
    execute_run 1 fixtures/mixed.json ||
        return 1

    assert_report '
        any(
            .tasks[];
            .id == "database" and
            .exit_status == 7
        )
    '
}

test_timeout() {
    execute_run 1 fixtures/timeout.json --jobs 2 ||
        return 1

    assert_report '
        .summary.timed_out == 1 and
        .summary.succeeded == 1 and
        any(
            .tasks[];
            .id == "slow-dependency" and
            .exit_status == 124
        )
    '
}

test_missing_executable() {
    jq -n '
        {
            schema_version: 1,
            tasks: [{
                id: "missing",
                command: ["p09-missing-executable-8192"],
                timeout_seconds: 5
            }]
        }
    ' > "$WORK/missing-executable.json" ||
        return 1

    execute_run 1 "$WORK/missing-executable.json" ||
        return 1

    assert_report '
        .summary.execution_errors == 1 and
        .tasks[0].exit_status == 127
    '
}

test_literal_arguments() {
    local sandbox

    sandbox="$WORK/literal"
    mkdir "$sandbox" || return 1

    jq -n '
        {
            schema_version: 1,
            tasks: [{
                id: "literal",
                command: [
                    "printf", "%s\n",
                    "$(touch unexpected-file)",
                    "value with spaces",
                    ""
                ],
                timeout_seconds: 5
            }]
        }
    ' > "$WORK/literal.json" ||
        return 1

    cd "$sandbox" || return 1

    execute_run 0 "$WORK/literal.json" ||
        return 1

    [[ ! -e unexpected-file ]] ||
        return 1

    printf '%s\n' \
        '$(touch unexpected-file)' \
        'value with spaces' \
        '' > "$WORK/expected-literal.txt"

    cmp \
        "$WORK/expected-literal.txt" \
        "$RUN/tasks/literal/stdout.log"
}

test_output_separation() {
    jq -n '
        {
            schema_version: 1,
            tasks: [{
                id: "streams",
                command: [
                    "bash", "-c",
                    "printf normal; printf diagnostic >&2"
                ],
                timeout_seconds: 5
            }]
        }
    ' > "$WORK/streams.json" ||
        return 1

    execute_run 0 "$WORK/streams.json" ||
        return 1

    [[ $(cat "$RUN/tasks/streams/stdout.log") == normal &&
       $(cat "$RUN/tasks/streams/stderr.log") == diagnostic ]]
}

test_rapid_tasks() {
    jq -n '
        {
            schema_version: 1,
            tasks: [
                range(1; 31) |
                {
                    id: ("rapid-" + tostring),
                    command: ["true"],
                    timeout_seconds: 5
                }
            ]
        }
    ' > "$WORK/rapid.json" ||
        return 1

    execute_run 0 "$WORK/rapid.json" --jobs 8 ||
        return 1

    assert_report '
        .summary.total == 30 and
        .summary.succeeded == 30 and
        .peak_active_tasks <= 8 and
        (.tasks | length) == 30
    '
}

test_event_completeness() {
    execute_run 0 fixtures/normal.json --jobs 3 ||
        return 1

    jq -se '
        group_by(.task_id) |
        length == 6 and
        all(
            .[];
            length == 3 and
            .[0].state == "pending" and
            .[1].state == "running" and
            .[2].state == "succeeded"
        )
    ' "$RUN/events.jsonl"
}

test_cancellation() {
    local pid
    local status
    local ready=0
    local attempt
    local count

    "$APP" run fixtures/cancellation.json \
        --jobs 2 \
        --output "$WORK/cancel-runs" \
        > "$WORK/cancel-path.txt" \
        2> "$WORK/cancel-diagnostics.txt" &

    pid=$!

    for attempt in {1..150}
    do
        count=$(
            grep -c 'Started task=' \
                "$WORK/cancel-diagnostics.txt"
        ) || :

        if (( count >= 2 )); then
            ready=1
            break
        fi

        sleep 0.1
    done

    kill -TERM "$pid" 2>/dev/null || :

    wait "$pid"
    status=$?

    (( ready == 1 && status == 143 )) ||
        return 1

    RUN=$(cat "$WORK/cancel-path.txt")

    assert_report '
        .cancellation_signal == 15 and
        .summary.cancelled == 2 and
        .summary.skipped == 1
    '
}

test_multiple_documents() {
    cat fixtures/normal.json \
        fixtures/normal.json \
        > "$WORK/multiple.json" ||
        return 1

    expect_status 2 \
        "$APP" validate "$WORK/multiple.json"
}

test_empty_manifest() {
    printf '{"schema_version":1,"tasks":[]}\n' \
        > "$WORK/empty.json"

    expect_status 2 \
        "$APP" validate "$WORK/empty.json"
}

test_output_path_spaces() {
    local status

    RUN=$(
        "$APP" run fixtures/timeout.json \
            --output "$WORK/path with spaces"
    )

    status=$?

    (( status == 1 )) &&
        [[ -f $RUN/report.json ]]
}

test_report_reader() {
    execute_run 0 fixtures/normal.json --jobs 6 ||
        return 1

    "$APP" report "$RUN" |
        jq -e '.summary.succeeded == 6'
}

test_missing_report() {
    expect_status 3 \
        "$APP" report "$WORK/nonexistent"
}

test_invalid_output() {
    touch "$WORK/not-directory" ||
        return 1

    expect_status 3 \
        "$APP" run fixtures/normal.json \
        --output "$WORK/not-directory"
}

test_reserved_status() {
    jq -n '
        {
            schema_version: 1,
            tasks: [{
                id: "reserved",
                command: ["bash", "-c", "exit 124"],
                timeout_seconds: 30
            }]
        }
    ' > "$WORK/reserved.json" ||
        return 1

    execute_run 1 "$WORK/reserved.json" ||
        return 1

    assert_report '
        .tasks[0].state == "timed_out" and
        .tasks[0].exit_status == 124
    '
}

printf 'TASKCTL INTEGRATION VALIDATION\n\n'

run_test "Application help" test_help
run_test "Missing command" test_missing_command
run_test "Unknown command" test_unknown_command
run_test "Valid manifest" test_valid_manifest
run_test "Missing manifest" test_missing_manifest
run_test "Duplicate identifiers" test_duplicate_ids
run_test "Invalid identifier" test_invalid_id
run_test "Empty command" test_empty_command
run_test "Invalid timeout" test_invalid_timeout
run_test "Invalid concurrency" test_invalid_jobs
run_test "Invalid policy" test_invalid_policy
run_test "Normal concurrent execution" test_normal_execution
run_test "Sequential execution" test_sequential_execution
run_test "Continue policy" test_continue_policy
run_test "Fail-fast policy" test_fail_fast
run_test "Task exit status" test_task_exit_status
run_test "Timeout enforcement" test_timeout
run_test "Missing executable" test_missing_executable
run_test "Literal argument preservation" test_literal_arguments
run_test "Output stream separation" test_output_separation
run_test "Rapid task completion" test_rapid_tasks
run_test "Event completeness" test_event_completeness
run_test "Manager cancellation" test_cancellation
run_test "Multiple JSON documents" test_multiple_documents
run_test "Empty manifest" test_empty_manifest
run_test "Output path with spaces" test_output_path_spaces
run_test "Report reader" test_report_reader
run_test "Missing report" test_missing_report
run_test "Invalid output directory" test_invalid_output
run_test "Reserved status behavior" test_reserved_status

printf '\nPassed: %s\n' "$passed"
printf 'Failed: %s\n' "$failed"
printf 'Evidence directory: %s\n' "$WORK"

if (( failed > 0 )); then
    printf 'VALIDATION FAILED\n'
    exit 1
fi

printf 'VALIDATION PASSED\n'
exit 0
