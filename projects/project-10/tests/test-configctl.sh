#!/usr/bin/env bash

set -o pipefail
umask 077

PROJECT=$(
    cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")/.." &&
    pwd -P
) || exit 1

APP="$PROJECT/bin/configctl"
POLICY="$PROJECT/policies/production.json"
FIXTURE="$PROJECT/fixtures/create-lab.sh"

WORK=$(mktemp -d "$PROJECT/tests/p10-test.XXXXXXXX") ||
    exit 1

passed=0
failed=0
number=0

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

run_test() {
    local description=$1
    local function_name=$2

    number=$((number + 1))

    CASE="$WORK/case-$number"
    LAB="$CASE/lab"
    REPORT="$CASE/report.json"

    if (
        mkdir -- "$CASE" &&
        "$FIXTURE" "$LAB" &&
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

scan() {
    local expected=$1

    shift

    expect_status "$expected" \
        "$APP" scan "$POLICY" "$LAB" "$@" \
        > "$REPORT"
}

assert_report() {
    jq -e "$1" "$REPORT" >/dev/null
}

modify_config() {
    local filter=$1

    jq "$filter" "$LAB/etc/application.json" \
        > "$CASE/modified.json" ||
        return 1

    cat "$CASE/modified.json" \
        > "$LAB/etc/application.json"
}

create_baseline() {
    "$APP" baseline \
        "$POLICY" "$LAB" "$CASE/baseline.json"
}

drift() {
    local expected=$1

    expect_status "$expected" \
        "$APP" drift "$LAB" "$CASE/baseline.json" \
        > "$REPORT"
}

make_exception() {
    local rule=$1
    local offset=$2
    local expiration

    expiration=$(
        date -u -d "$offset" \
            '+%Y-%m-%dT%H:%M:%SZ'
    ) || return 1

    jq -n \
        --arg rule "$rule" \
        --arg expiration "$expiration" \
        '{
            schema_version: 1,
            exceptions: [{
                rule_id: $rule,
                owner: "test-engineering",
                reason: "Controlled integration test",
                approval_reference: "TEST-001",
                expires_at: $expiration
            }]
        }' > "$CASE/exceptions.json"
}

test_help() {
    expect_status 0 "$APP" --help
}

test_missing_command() {
    expect_status 2 "$APP"
}

test_valid_policy() {
    expect_status 0 "$APP" validate "$POLICY"
}

test_missing_policy() {
    expect_status 3 \
        "$APP" validate "$CASE/missing.json"
}

test_duplicate_rules() {
    jq '.rules += [.rules[0]]' "$POLICY" \
        > "$CASE/invalid.json" ||
        return 1

    expect_status 2 \
        "$APP" validate "$CASE/invalid.json"
}

test_unsupported_rule() {
    jq '.rules[0].type = "execute_command"' "$POLICY" \
        > "$CASE/invalid.json" ||
        return 1

    expect_status 2 \
        "$APP" validate "$CASE/invalid.json"
}

test_absolute_path() {
    jq '.rules[0].path = "/etc/passwd"' "$POLICY" \
        > "$CASE/invalid.json" ||
        return 1

    expect_status 2 \
        "$APP" validate "$CASE/invalid.json"
}

test_traversal() {
    jq '.rules[0].path = "../outside"' "$POLICY" \
        > "$CASE/invalid.json" ||
        return 1

    expect_status 2 \
        "$APP" validate "$CASE/invalid.json"
}

test_clean_scan() {
    scan 0 ||
        return 1

    assert_report '
        .summary.total == 12 and
        .summary.passed == 12 and
        .summary.failed == 0 and
        .summary.errors == 0
    '
}

test_boolean_violation() {
    modify_config '.debug = true' ||
        return 1

    scan 1 ||
        return 1

    assert_report '
        .summary.failed == 1 and
        any(
            .results[];
            .id == "APP-003" and .state == "FAIL"
        )
    '
}

test_type_mismatch() {
    modify_config '.debug = "false"' ||
        return 1

    scan 1 ||
        return 1

    assert_report '.summary.failed == 1'
}

test_numeric_range() {
    modify_config '.request_timeout = 120' ||
        return 1

    scan 1 ||
        return 1

    assert_report '
        any(
            .results[];
            .id == "APP-006" and
            .reason == "value_outside_approved_range"
        )
    '
}

test_range_boundaries() {
    modify_config '.request_timeout = 10' ||
        return 1

    scan 0 ||
        return 1

    modify_config '.request_timeout = 60' ||
        return 1

    scan 0
}

test_missing_property() {
    modify_config 'del(.request_timeout)' ||
        return 1

    scan 1 ||
        return 1

    assert_report '
        any(
            .results[];
            .id == "APP-006" and
            .reason == "configuration_key_missing"
        )
    '
}

test_permission_violation() {
    chmod 0644 "$LAB/security/credentials.conf" ||
        return 1

    scan 1 ||
        return 1

    assert_report '
        any(
            .results[];
            .id == "SEC-002" and
            .state == "FAIL" and
            .observed == "0644"
        )
    '
}

test_missing_resource() {
    rm -- "$LAB/etc/service.conf" ||
        return 1

    scan 1 ||
        return 1

    assert_report '.summary.failed == 2'
}

test_malformed_configuration() {
    printf '{"debug":\n' \
        > "$LAB/etc/application.json" ||
        return 1

    scan 4 ||
        return 1

    assert_report '.summary.errors == 6'
}

test_symbolic_link() {
    mv \
        "$LAB/etc/service.conf" \
        "$CASE/external.conf" ||
        return 1

    ln -s \
        "$CASE/external.conf" \
        "$LAB/etc/service.conf" ||
        return 1

    scan 4 ||
        return 1

    assert_report '.summary.errors == 2'
}

test_active_exception() {
    modify_config '.debug = true' ||
        return 1

    make_exception APP-003 '+1 hour' ||
        return 1

    scan 0 --exceptions "$CASE/exceptions.json" ||
        return 1

    assert_report '
        .summary.passed == 11 and
        .summary.exempted == 1 and
        .summary.failed == 0
    '
}

test_expired_exception() {
    modify_config '.debug = true' ||
        return 1

    make_exception APP-003 '-1 hour' ||
        return 1

    scan 1 --exceptions "$CASE/exceptions.json" ||
        return 1

    assert_report '
        .summary.failed == 1 and
        .summary.exempted == 0
    '
}

test_unknown_exception() {
    make_exception UNKNOWN-001 '+1 hour' ||
        return 1

    scan 2 --exceptions "$CASE/exceptions.json"
}

test_exception_cannot_hide_error() {
    printf '{"debug":\n' \
        > "$LAB/etc/application.json" ||
        return 1

    make_exception APP-003 '+1 hour' ||
        return 1

    scan 4 --exceptions "$CASE/exceptions.json" ||
        return 1

    assert_report '
        .summary.errors == 6 and
        .summary.exempted == 0
    '
}

test_clean_baseline() {
    create_baseline ||
        return 1

    jq -e '
        (.resources | length) == 3
    ' "$CASE/baseline.json"
}

test_unchanged_drift() {
    create_baseline ||
        return 1

    drift 0 ||
        return 1

    assert_report '
        .summary.unchanged == 3 and
        .summary.drifted == 0
    '
}

test_content_drift() {
    create_baseline ||
        return 1

    modify_config '.request_timeout = 45' ||
        return 1

    drift 1 ||
        return 1

    assert_report '
        .summary.drifted == 1 and
        any(
            .results[];
            .path == "etc/application.json" and
            .content_changed == true and
            .mode_changed == false
        )
    '
}

test_permission_drift() {
    create_baseline ||
        return 1

    chmod 0644 "$LAB/security/credentials.conf" ||
        return 1

    drift 1 ||
        return 1

    assert_report '
        any(
            .results[];
            .path == "security/credentials.conf" and
            .content_changed == false and
            .mode_changed == true
        )
    '
}

test_baseline_overwrite() {
    local before
    local after

    create_baseline ||
        return 1

    before=$(sha256sum < "$CASE/baseline.json") ||
        return 1

    expect_status 2 \
        "$APP" baseline \
        "$POLICY" "$LAB" "$CASE/baseline.json" ||
        return 1

    after=$(sha256sum < "$CASE/baseline.json") ||
        return 1

    [[ $before == "$after" ]]
}

test_noncompliant_baseline() {
    modify_config '.debug = true' ||
        return 1

    expect_status 1 \
        "$APP" baseline \
        "$POLICY" "$LAB" "$CASE/baseline.json" ||
        return 1

    [[ ! -e $CASE/baseline.json ]]
}

test_error_precedence() {
    chmod 0644 "$LAB/security/credentials.conf" ||
        return 1

    printf '{"debug":\n' \
        > "$LAB/etc/application.json" ||
        return 1

    scan 4 ||
        return 1

    assert_report '
        .summary.errors == 6 and
        .summary.failed == 1
    '
}

test_report_consistency() {
    modify_config '
        .debug = true |
        .tls_enabled = false
    ' || return 1

    scan 1 ||
        return 1

    assert_report '
        .summary.total ==
        (
            .summary.passed +
            .summary.failed +
            .summary.exempted +
            .summary.errors
        ) and
        (.results | length) == .summary.total
    '
}

printf 'CONFIGCTL INTEGRATION VALIDATION\n\n'

run_test "Application help" test_help
run_test "Missing command" test_missing_command
run_test "Valid policy" test_valid_policy
run_test "Missing policy" test_missing_policy
run_test "Duplicate rules" test_duplicate_rules
run_test "Unsupported rule" test_unsupported_rule
run_test "Absolute path rejection" test_absolute_path
run_test "Traversal rejection" test_traversal
run_test "Clean compliance scan" test_clean_scan
run_test "Boolean violation" test_boolean_violation
run_test "JSON type mismatch" test_type_mismatch
run_test "Numeric range violation" test_numeric_range
run_test "Inclusive range boundaries" test_range_boundaries
run_test "Missing JSON property" test_missing_property
run_test "Permission violation" test_permission_violation
run_test "Missing resource" test_missing_resource
run_test "Malformed configuration" test_malformed_configuration
run_test "Symbolic link rejection" test_symbolic_link
run_test "Active exception" test_active_exception
run_test "Expired exception" test_expired_exception
run_test "Unknown exception" test_unknown_exception
run_test "Exception cannot conceal error" test_exception_cannot_hide_error
run_test "Baseline creation" test_clean_baseline
run_test "Unchanged resources" test_unchanged_drift
run_test "Content drift" test_content_drift
run_test "Permission drift" test_permission_drift
run_test "Baseline overwrite protection" test_baseline_overwrite
run_test "Noncompliant baseline refusal" test_noncompliant_baseline
run_test "Inspection error precedence" test_error_precedence
run_test "Report consistency" test_report_consistency

printf '\nPassed: %s\n' "$passed"
printf 'Failed: %s\n' "$failed"
printf 'Evidence directory: %s\n' "$WORK"

if (( failed > 0 )); then
    printf 'VALIDATION FAILED\n'
    exit 1
fi

printf 'VALIDATION PASSED\n'
exit 0
