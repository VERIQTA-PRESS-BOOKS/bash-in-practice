#!/usr/bin/env bash

set -o pipefail
umask 077

ROOT=$(
    cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")/.." &&
    pwd -P
) || exit 1

APP="$ROOT/bin/logctl"

NORMAL="$ROOT/fixtures/normal/application.jsonl"
INCIDENT="$ROOT/fixtures/incident/application.jsonl"
INVALID="$ROOT/fixtures/invalid/application.jsonl"
ROTATED="$ROOT/fixtures/rotated/application.jsonl.gz"
BOUNDARY="$ROOT/fixtures/boundary/application.jsonl"

WORK=$(mktemp -d "$ROOT/tests/p08-test.XXXXXXXX") ||
    exit 1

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
      2> "$WORK/test-$number.stderr"; then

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
        printf 'Expected status %s; observed %s\n' \
            "$expected" "$actual" >&2

        return 1
    fi
}

assert_json() {
    local expression=$1
    shift

    "$@" |
        jq -e "$expression" >/dev/null
}

test_help() {
    expect_status 0 "$APP" --help
}

test_missing_command() {
    expect_status 2 "$APP"
}

test_unknown_command() {
    expect_status 2 "$APP" unknown "$NORMAL"
}

test_missing_file() {
    expect_status 3 "$APP" summary "$WORK/missing"
}

test_normal_validation() {
    assert_json '
        .valid_records == 20 and
        .rejected_records == 0
    ' "$APP" validate "$NORMAL"
}

test_incident_validation() {
    assert_json '
        .valid_records == 45 and
        .rejected_records == 0
    ' "$APP" validate "$INCIDENT"
}

test_invalid_validation() {
    expect_status 1 \
        "$APP" validate "$INVALID" \
        > "$WORK/invalid.json" ||
        return 1

    jq -e '
        .total_records == 6 and
        .rejected_records == 6
    ' "$WORK/invalid.json"
}

test_normal_summary() {
    assert_json '
        .total_events == 20 and
        .error_events == 0 and
        .requests.completed == 20 and
        .requests.failed == 0
    ' "$APP" summary "$NORMAL"
}

test_incident_summary() {
    assert_json '
        .total_events == 45 and
        .error_events == 18 and
        .requests.completed == 10 and
        .requests.failed == 6 and
        .requests.failure_rate_percent == 60
    ' "$APP" summary "$INCIDENT"
}

test_combined_summary() {
    assert_json '
        .total_events == 65 and
        .requests.completed == 30 and
        .requests.failure_rate_percent == 20
    ' "$APP" summary "$NORMAL" "$INCIDENT"
}

test_normal_latency() {
    assert_json '
        .samples == 20 and
        .minimum_ms == 110 and
        .maximum_ms == 300 and
        .mean_ms == 205 and
        .median_ms == 205 and
        .p95_ms == 290 and
        .p99_ms == 300
    ' "$APP" latency "$NORMAL"
}

test_incident_latency() {
    assert_json '
        .samples == 10 and
        .minimum_ms == 250 and
        .maximum_ms == 3000 and
        .mean_ms == 1900 and
        .median_ms == 3000 and
        .p95_ms == 3000 and
        .p99_ms == 3000
    ' "$APP" latency "$INCIDENT"
}

test_error_filter() {
    "$APP" filter --level ERROR "$INCIDENT" |
        jq -se 'length == 18'
}

test_service_filter() {
    "$APP" filter --service database "$INCIDENT" |
        jq -se 'length == 10'
}

test_combined_filter() {
    "$APP" filter \
        --service database \
        --level ERROR "$INCIDENT" |
        jq -se 'length == 6'
}

test_event_filter() {
    "$APP" filter \
        --event payment_timeout "$INCIDENT" |
        jq -se 'length == 6'
}

test_time_filter() {
    "$APP" filter \
        --from 2026-01-15T10:05:00Z \
        --to 2026-01-15T10:06:00Z \
        "$INCIDENT" |
        jq -se 'length == 20'
}

test_adjacent_window() {
    "$APP" filter \
        --from 2026-01-15T10:06:00Z \
        --to 2026-01-15T10:07:00Z \
        "$INCIDENT" |
        jq -se 'length == 25'
}

test_invalid_time_range() {
    expect_status 2 \
        "$APP" filter \
        --from 2026-01-15T10:10:00Z \
        --to 2026-01-15T10:00:00Z \
        "$INCIDENT"
}

test_trace() {
    assert_json '
        .event_count == 4 and
        .observed_span_seconds == 3 and
        .events[1].service == "database" and
        .events[3].status == 504
    ' "$APP" trace req-incident-001 "$INCIDENT"
}

test_unknown_trace() {
    assert_json '
        .event_count == 0 and
        .observed_span_seconds == null
    ' "$APP" trace req-not-found "$INCIDENT"
}

test_error_report() {
    assert_json '
        .total_errors == 18 and
        (.by_service | length) == 3
    ' "$APP" errors "$INCIDENT"
}

test_normal_detection() {
    assert_json '.alert_count == 0' \
        "$APP" detect "$NORMAL"
}

test_incident_detection() {
    expect_status 5 \
        "$APP" detect "$INCIDENT" \
        > "$WORK/alerts.json" ||
        return 1

    jq -e '
        .alert_count == 4 and
        (
            [.alerts[].type] |
            index("high_failure_rate") != null
        )
    ' "$WORK/alerts.json"
}

test_error_burst() {
    expect_status 5 \
        "$APP" detect "$INCIDENT" \
        > "$WORK/burst.json" ||
        return 1

    jq -e '
        [
            .alerts[] |
            select(.type == "error_burst")
        ] |
        length == 1 and
        .[0].observed == 15
    ' "$WORK/burst.json"
}

test_compressed_input() {
    assert_json '.total_events == 20' \
        "$APP" summary "$ROTATED"
}

test_corrupted_gzip() {
    printf 'invalid gzip\n' > "$WORK/corrupt.gz"

    expect_status 3 \
        "$APP" summary "$WORK/corrupt.gz" \
        > "$WORK/corrupt-output.json" ||
        return 1

    [[ ! -s $WORK/corrupt-output.json ]]
}

test_empty_input() {
    : > "$WORK/empty.jsonl"

    assert_json '
        .total_events == 0 and
        .requests.failure_rate_percent == null and
        .latency.p95_ms == null
    ' "$APP" summary "$WORK/empty.jsonl"
}

test_strict_invalid() {
    expect_status 1 \
        "$APP" summary "$INVALID"
}

test_partial_report() {
    cat "$NORMAL" "$INVALID" > "$WORK/mixed.jsonl" ||
        return 1

    assert_json '
        .completeness == "partial" and
        .ingestion.rejected_records == 6 and
        .analysis.total_events == 20
    ' "$APP" report --allow-invalid "$WORK/mixed.jsonl"
}

test_json_report() {
    assert_json '
        .schema_version == 1 and
        .completeness == "complete" and
        .detection.alert_count == 4
    ' "$APP" report "$INCIDENT"
}

test_text_report() {
    "$APP" report --format text "$INCIDENT" \
        > "$WORK/report.txt" ||
        return 1

    grep -Fq 'Failure rate (%): 60' "$WORK/report.txt"
}

test_invalid_config() {
    printf '{"window_seconds":0}\n' \
        > "$WORK/invalid-config.json"

    expect_status 2 \
        "$APP" detect \
        --config "$WORK/invalid-config.json" \
        "$INCIDENT"
}

test_space_filename() {
    cp "$NORMAL" "$WORK/log with spaces.jsonl" ||
        return 1

    assert_json '.total_events == 20' \
        "$APP" summary "$WORK/log with spaces.jsonl"
}

test_literal_message() {
    mkdir "$WORK/injection" || return 1

    (
        cd "$WORK/injection" || exit 1

        "$APP" filter "$BOUNDARY" > output.jsonl ||
            exit 1

        [[ ! -e unexpected-file ]] ||
            exit 1

        jq -se '
            length == 3 and
            .[1].message ==
                "Literal $(touch unexpected-file)"
        ' output.jsonl
    )
}

test_reversed_trace() {
    tac "$INCIDENT" > "$WORK/reversed.jsonl" ||
        return 1

    assert_json '
        .event_count == 4 and
        .events[0].epoch < .events[3].epoch
    ' "$APP" trace \
        req-incident-001 "$WORK/reversed.jsonl"
}

test_invalid_severity() {
    expect_status 2 \
        "$APP" filter --level UNKNOWN "$NORMAL"
}

test_invalid_date() {
    expect_status 2 \
        "$APP" filter \
        --from 2026-02-30T10:00:00Z \
        "$NORMAL"
}

test_boundary_records() {
    assert_json '
        .valid_records == 3 and
        .rejected_records == 0
    ' "$APP" validate "$BOUNDARY"
}

test_insufficient_samples() {
    head -n 1 "$NORMAL" > "$WORK/small.jsonl" ||
        return 1

    assert_json '.alert_count == 0' \
        "$APP" detect "$WORK/small.jsonl"
}

printf 'LOGCTL INTEGRATION VALIDATION\n\n'

run_test "Application help" test_help
run_test "Missing command" test_missing_command
run_test "Unknown command" test_unknown_command
run_test "Missing input file" test_missing_file
run_test "Normal validation" test_normal_validation
run_test "Incident validation" test_incident_validation
run_test "Invalid record rejection" test_invalid_validation
run_test "Normal summary" test_normal_summary
run_test "Incident summary" test_incident_summary
run_test "Combined summary" test_combined_summary
run_test "Normal latency" test_normal_latency
run_test "Incident latency" test_incident_latency
run_test "Error filter" test_error_filter
run_test "Service filter" test_service_filter
run_test "Combined filter" test_combined_filter
run_test "Event filter" test_event_filter
run_test "Time filter" test_time_filter
run_test "Adjacent time window" test_adjacent_window
run_test "Invalid time range" test_invalid_time_range
run_test "Request correlation" test_trace
run_test "Unknown request" test_unknown_trace
run_test "Error aggregation" test_error_report
run_test "Normal threshold detection" test_normal_detection
run_test "Incident threshold detection" test_incident_detection
run_test "Error burst detection" test_error_burst
run_test "Compressed input" test_compressed_input
run_test "Corrupted compressed input" test_corrupted_gzip
run_test "Empty dataset" test_empty_input
run_test "Strict invalid rejection" test_strict_invalid
run_test "Partial analysis" test_partial_report
run_test "JSON report" test_json_report
run_test "Text report" test_text_report
run_test "Invalid configuration" test_invalid_config
run_test "Filename with spaces" test_space_filename
run_test "Literal message safety" test_literal_message
run_test "Out-of-order correlation" test_reversed_trace
run_test "Invalid severity" test_invalid_severity
run_test "Invalid calendar date" test_invalid_date
run_test "Boundary records" test_boundary_records
run_test "Insufficient samples" test_insufficient_samples

printf '\nPassed: %s\n' "$passed"
printf 'Failed: %s\n' "$failed"
printf 'Evidence directory: %s\n' "$WORK"

if (( failed > 0 )); then
    printf 'VALIDATION FAILED\n'
    exit 1
fi

printf 'VALIDATION PASSED\n'
exit 0
