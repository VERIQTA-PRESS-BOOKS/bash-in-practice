#!/usr/bin/env bash

set -u
set -o pipefail

umask 077

PROJECT_ROOT=$(
    cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." &&
    pwd -P
) || exit 1

TEST_ROOT=$(mktemp -d) || exit 1

cleanup() {
    rm -rf -- "$TEST_ROOT"
}

trap cleanup EXIT

trap 'exit 130' INT
trap 'exit 143' TERM

mkdir -p \
    "$TEST_ROOT/app" \
    "$TEST_ROOT/output" ||
    exit 1

cp -a \
    "$PROJECT_ROOT/bin" \
    "$PROJECT_ROOT/lib" \
    "$PROJECT_ROOT/config" \
    "$TEST_ROOT/app/" ||
    exit 1

mkdir -m 700 \
    "$TEST_ROOT/app/reports" ||
    exit 1

APP="$TEST_ROOT/app/bin/apimon"
CONFIG="$TEST_ROOT/app/config/endpoints.json"

STDOUT_FILE="$TEST_ROOT/output/stdout"
STDERR_FILE="$TEST_ROOT/output/stderr"

PASSED=0
FAILED=0
TOTAL=0
LAST_STATUS=0

export APIMON_LAB_TOKEN='lab-demo-token'

if ! curl --disable \
    --noproxy '*' \
    --silent \
    --show-error \
    --fail \
    --connect-timeout 1 \
    --max-time 2 \
    http://127.0.0.1:8080/healthy \
    > /dev/null
then
    printf \
        'Fixture server unavailable. Start fixtures/api-server.py\n' \
        >&2

    exit 2
fi

run_command() {
    "$@" > "$STDOUT_FILE" 2> "$STDERR_FILE"

    LAST_STATUS=$?
}

assert_status() {
    local expected=$1

    if (( LAST_STATUS != expected )); then

        printf \
            'Expected exit %s, received %s\n' \
            "$expected" "$LAST_STATUS" >&2

        return 1
    fi

    return 0
}

assert_json() {
    local expression=$1

    jq -e "$expression" \
        "$STDOUT_FILE" \
        >/dev/null 2>&1
}

run_test() {
    local name=$1
    local function_name=$2

    TOTAL=$((TOTAL + 1))

    if "$function_name"; then

        PASSED=$((PASSED + 1))

        printf '[PASS] %02d %s\n' \
            "$TOTAL" "$name"

    else

        FAILED=$((FAILED + 1))

        printf '[FAIL] %02d %s\n' \
            "$TOTAL" "$name"

        printf '%s\n' '--- stdout ---'
        cat "$STDOUT_FILE"

        printf '%s\n' '--- stderr ---'
        cat "$STDERR_FILE"
    fi
}

make_endpoint_config() {
    local path=$1
    local destination=$2

    jq \
        --arg url \
        "http://127.0.0.1:8080/$path" '

        .endpoints = [
            (
                .endpoints[0]
                | .id = "test-endpoint"
                | .url = $url
                | .auth_env = null
            )
        ]

    ' "$CONFIG" > "$destination"
}

test_version() {
    run_command "$APP" --version

    assert_status 0 &&
        grep -q '^apimon 1.0.0$' "$STDOUT_FILE"
}

test_valid_configuration() {
    run_command "$APP" validate

    assert_status 0
}

test_invalid_configuration() {
    local file="$TEST_ROOT/invalid-config.json"

    jq '.defaults.max_attempts = 99' \
        "$CONFIG" > "$file" || return 1

    run_command "$APP" validate "$file"

    assert_status 4
}

test_duplicate_endpoint() {
    local file="$TEST_ROOT/duplicate.json"

    jq '.endpoints += [.endpoints[0]]' \
        "$CONFIG" > "$file" || return 1

    run_command "$APP" validate "$file"

    assert_status 4
}

test_insecure_url() {
    local file="$TEST_ROOT/insecure.json"

    jq '
        .endpoints[0].url =
            "http://example.com/health"
    ' "$CONFIG" > "$file" || return 1

    run_command "$APP" validate "$file"

    assert_status 4
}

test_healthy_endpoint() {
    run_command "$APP" check inventory

    assert_status 0 &&
        assert_json '
            .state == "HEALTHY"
            and .http_status == 200
            and .attempts == 1
        '
}

test_unhealthy_endpoint() {
    run_command "$APP" check orders

    assert_status 2 &&
        assert_json '
            .state == "UNHEALTHY"
            and .http_status == 200
            and .reason == "application_health_failed"
        '
}

test_slow_endpoint() {
    run_command "$APP" check catalog

    assert_status 1 &&
        assert_json '
            .state == "DEGRADED"
            and .latency_ms >= 500
        '
}

test_authenticated_endpoint() {
    run_command "$APP" check authentication

    assert_status 0 &&
        assert_json '
            .state == "HEALTHY"
            and .http_status == 200
        '
}

test_missing_credential() {
    run_command env -u APIMON_LAB_TOKEN \
        "$APP" check authentication

    assert_status 3 &&
        assert_json '
            .state == "UNKNOWN"
            and .complete == false
            and .attempts == 0
        '
}

test_invalid_credential() {
    run_command env \
        APIMON_LAB_TOKEN=incorrect \
        "$APP" check authentication

    assert_status 3 &&
        assert_json '
            .http_status == 401
            and .attempts == 1
            and .complete == false
        '
}

test_invalid_token_characters() {
    run_command env \
        APIMON_LAB_TOKEN=$'invalid\nheader' \
        "$APP" check authentication

    assert_status 3 &&
        assert_json '
            .attempts == 0
            and .reason ==
                "credential_unavailable_or_invalid"
        '
}

test_unavailable_endpoint() {
    run_command "$APP" check payment

    assert_status 2 &&
        assert_json '
            .http_status == 503
            and .attempts == 2
            and .state == "UNHEALTHY"
        '
}

test_rate_limit() {
    run_command "$APP" check rate-limited

    assert_status 3 &&
        assert_json '
            .http_status == 429
            and .attempts == 2
            and .complete == false
        '
}

test_invalid_json() {
    run_command "$APP" check response-validation

    assert_status 2 &&
        assert_json '
            .reason ==
                "invalid_json_or_health_schema"
        '
}

test_wrong_schema() {
    local file="$TEST_ROOT/schema.json"

    make_endpoint_config \
        wrong-schema "$file" || return 1

    run_command "$APP" check test-endpoint "$file"

    assert_status 2 &&
        assert_json '
            .reason ==
                "invalid_json_or_health_schema"
        '
}

test_wrong_content_type() {
    local file="$TEST_ROOT/content-type.json"

    make_endpoint_config \
        wrong-content-type "$file" || return 1

    run_command "$APP" check test-endpoint "$file"

    assert_status 2 &&
        assert_json '
            .reason == "unexpected_content_type"
        '
}

test_redirect() {
    local file="$TEST_ROOT/redirect.json"

    make_endpoint_config \
        redirect "$file" || return 1

    run_command "$APP" check test-endpoint "$file"

    assert_status 2 &&
        assert_json '
            .http_status == 302
            and .attempts == 1
        '
}

test_response_size() {
    local file="$TEST_ROOT/size.json"

    make_endpoint_config \
        large "$file" || return 1

    run_command "$APP" check test-endpoint "$file"

    assert_status 2 &&
        assert_json '
            .curl_status == 63
            and .reason ==
                "response_size_limit_exceeded"
        '
}

test_timeout() {
    local file="$TEST_ROOT/timeout.json"

    make_endpoint_config \
        timeout "$file" || return 1

    run_command "$APP" check test-endpoint "$file"

    assert_status 3 &&
        assert_json '
            .curl_status == 28
            and .attempts == 2
            and .complete == false
        '
}

test_unknown_endpoint() {
    run_command "$APP" check nonexistent

    assert_status 4
}

test_invalid_concurrency() {
    run_command "$APP" run --jobs 0

    assert_status 4
}

test_excessive_concurrency() {
    run_command "$APP" run --jobs 17

    assert_status 4
}

test_invalid_format() {
    run_command "$APP" run --format xml

    assert_status 4
}

test_mixed_report() {
    run_command "$APP" run \
        --jobs 3 \
        --format json

    assert_status 2 &&
        assert_json '
            .overall == "UNHEALTHY"
            and .complete == false
            and .summary.total == 7
            and .summary.healthy == 2
            and .summary.degraded == 1
            and .summary.unhealthy == 3
            and .summary.unknown == 1
            and .summary.errors == 0
            and .summary.attempts == 9
        '
}

test_report_order() {
    run_command "$APP" run \
        --jobs 3 \
        --format json

    assert_status 2 &&
        assert_json '
            [.endpoints[].id] == [
                "inventory",
                "orders",
                "catalog",
                "authentication",
                "payment",
                "rate-limited",
                "response-validation"
            ]
        '
}

test_healthy_report() {
    local file="$TEST_ROOT/healthy.json"

    make_endpoint_config \
        healthy "$file" || return 1

    run_command "$APP" run \
        --config "$file" \
        --format json

    assert_status 0 &&
        assert_json '
            .overall == "HEALTHY"
            and .complete == true
            and .summary.total == 1
        '
}

test_degraded_report() {
    local file="$TEST_ROOT/degraded.json"

    make_endpoint_config \
        slow "$file" || return 1

    run_command "$APP" run \
        --config "$file" \
        --format json

    assert_status 1 &&
        assert_json '
            .overall == "DEGRADED"
            and .complete == true
        '
}

test_unknown_report() {
    local file="$TEST_ROOT/unknown.json"

    make_endpoint_config \
        rate-limited "$file" || return 1

    run_command "$APP" run \
        --config "$file" \
        --format json

    assert_status 3 &&
        assert_json '
            .overall == "UNKNOWN"
            and .complete == false
        '
}

test_latest_report() {
    local file="$TEST_ROOT/app/reports/latest.json"

    [[ -L "$file" && -f "$file" ]] &&
        jq -e '.schema_version == 1' \
            "$file" >/dev/null
}

test_report_rendering() {
    run_command "$APP" report \
        "$TEST_ROOT/app/reports/latest.json"

    assert_status 0 &&
        grep -q \
            'APIMON OPERATIONAL REPORT' \
            "$STDOUT_FILE"
}

test_malformed_report() {
    local file="$TEST_ROOT/malformed.json"

    printf '{"overall":' > "$file" ||
        return 1

    run_command "$APP" report "$file"

    assert_status 4
}

test_evidence_permissions() {
    local mode

    mode=$(
        stat -c '%a' "$TEST_ROOT/app/reports"
    ) || return 1

    [[ "$mode" == "700" ]]
}

test_scheduler_lock() {
    local lock_file

    lock_file="$TEST_ROOT/app/reports/scheduled-monitor.lock"

    (
        exec 8>>"$lock_file" || exit 1

        flock -x 8 || exit 1

        "$TEST_ROOT/app/bin/scheduled-monitor" \
            > "$STDOUT_FILE" \
            2> "$STDERR_FILE"

        status=$?

        [[ "$status" == "75" ]]
    )
}

test_unique_run_directories() {
    local before after file

    file="$TEST_ROOT/unique.json"

    make_endpoint_config healthy "$file" ||
        return 1

    before=$(
        find "$TEST_ROOT/app/reports" \
            -maxdepth 1 \
            -type d \
            -name 'run.*' |
            wc -l
    ) || return 1

    run_command "$APP" run \
        --config "$file" \
        --format json

    assert_status 0 || return 1

    run_command "$APP" run \
        --config "$file" \
        --format json

    assert_status 0 || return 1

    after=$(
        find "$TEST_ROOT/app/reports" \
            -maxdepth 1 \
            -type d \
            -name 'run.*' |
            wc -l
    ) || return 1

    (( after == before + 2 ))
}

run_test "Application version" \
    test_version

run_test "Valid configuration" \
    test_valid_configuration

run_test "Invalid retry configuration" \
    test_invalid_configuration

run_test "Duplicate endpoint rejection" \
    test_duplicate_endpoint

run_test "Insecure external URL rejection" \
    test_insecure_url

run_test "Healthy endpoint" \
    test_healthy_endpoint

run_test "Application-level health failure" \
    test_unhealthy_endpoint

run_test "Slow endpoint classification" \
    test_slow_endpoint

run_test "Authenticated endpoint" \
    test_authenticated_endpoint

run_test "Missing credential" \
    test_missing_credential

run_test "Incorrect credential" \
    test_invalid_credential

run_test "Unsafe credential characters" \
    test_invalid_token_characters

run_test "Unavailable endpoint retries" \
    test_unavailable_endpoint

run_test "Rate-limit handling" \
    test_rate_limit

run_test "Invalid JSON response" \
    test_invalid_json

run_test "Invalid response schema" \
    test_wrong_schema

run_test "Unexpected content type" \
    test_wrong_content_type

run_test "Redirect handling" \
    test_redirect

run_test "Response-size limit" \
    test_response_size

run_test "Request timeout" \
    test_timeout

run_test "Unknown endpoint rejection" \
    test_unknown_endpoint

run_test "Zero concurrency rejection" \
    test_invalid_concurrency

run_test "Excessive concurrency rejection" \
    test_excessive_concurrency

run_test "Invalid output format" \
    test_invalid_format

run_test "Mixed report aggregation" \
    test_mixed_report

run_test "Deterministic endpoint ordering" \
    test_report_order

run_test "Healthy overall report" \
    test_healthy_report

run_test "Degraded overall report" \
    test_degraded_report

run_test "Unknown overall report" \
    test_unknown_report

run_test "Latest report publication" \
    test_latest_report

run_test "Historical report rendering" \
    test_report_rendering

run_test "Malformed report rejection" \
    test_malformed_report

run_test "Evidence directory permissions" \
    test_evidence_permissions

run_test "Scheduled execution locking" \
    test_scheduler_lock

run_test "Unique monitoring run directories" \
    test_unique_run_directories

printf '\n'
printf 'Total:  %s\n' "$TOTAL"
printf 'Passed: %s\n' "$PASSED"
printf 'Failed: %s\n' "$FAILED"

if (( FAILED > 0 )); then
    exit 1
fi

exit 0
