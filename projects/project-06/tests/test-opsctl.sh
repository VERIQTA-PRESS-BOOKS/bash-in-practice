#!/usr/bin/env bash

# Bash in Practice
# Project 06 — CLI integration validation

test_dir=$(
    cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")" &&
    pwd -P
) || exit 1

project_dir=$(dirname -- "$test_dir")

app="$project_dir/bin/opsctl"

workspace=$(mktemp -d "$test_dir/opsctl-test.XXXXXXXX") ||
    exit 1

passed=0
failed=0
number=0

stdout_file=
stderr_file=

run_test() {
    local description=$1
    shift

    number=$((number + 1))

    stdout_file="$workspace/test-$number.stdout"
    stderr_file="$workspace/test-$number.stderr"

    if ( "$@" ) > "$workspace/test-$number.runner" 2>&1; then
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

    "$app" "$@" > "$stdout_file" 2> "$stderr_file"

    actual=$?

    if (( actual != expected )); then
        printf 'Expected status %s; observed %s\n' \
            "$expected" "$actual" >&2
        return 1
    fi

    return 0
}

test_help() {
    expect_status 0 --help || return 1
    grep -Fq 'USAGE:' "$stdout_file"
}

test_version() {
    expect_status 0 --version || return 1
    grep -Fxq 'opsctl 1.0.0' "$stdout_file"
}

test_missing_command() {
    expect_status 2
}

test_unknown_command() {
    expect_status 2 nonexistent
}

test_unknown_subcommand() {
    expect_status 2 system nonexistent
}

test_unknown_global_option() {
    expect_status 2 --unknown system info
}

test_missing_option_value() {
    expect_status 2 disk check --threshold
}

test_invalid_format() {
    expect_status 2 --format xml system info
}

test_conflicting_options() {
    expect_status 2 --verbose --quiet system info
}

test_system_text() {
    expect_status 0 system info || return 1
    grep -q '^Hostname:' "$stdout_file"
}

test_system_json() {
    expect_status 0 --format json system info ||
        return 1

    jq -e '
        (.hostname | type == "string") and
        (.kernel | type == "string") and
        (.architecture | type == "string") and
        (.timestamp | type == "string")
    ' "$stdout_file" >/dev/null
}

test_stream_separation() {
    expect_status 0 \
        --verbose --format json system info ||
        return 1

    jq -e 'type == "object"' \
        "$stdout_file" >/dev/null || return 1

    grep -Fq 'level=DEBUG ' "$stderr_file"
}

test_unhealthy_disk() {
    expect_status 1 \
        --format json disk check --threshold 0 ||
        return 1

    jq -e '
        .status == "unhealthy" and
        .threshold_percent == 0
    ' "$stdout_file" >/dev/null
}

test_invalid_threshold() {
    expect_status 2 disk check --threshold 101
}

test_arithmetic_input() {
    expect_status 2 disk check --threshold '80+20'
}

test_missing_filesystem() {
    expect_status 3 disk check \
        --path "$workspace/nonexistent"
}

test_valid_configuration() {
    expect_status 0 \
        --format json config validate \
        --file "$project_dir/fixtures/valid.conf" ||
        return 1

    jq -e '
        .status == "valid" and .errors == 0
    ' "$stdout_file" >/dev/null
}

test_invalid_configuration() {
    expect_status 1 \
        --format json config validate \
        --file "$project_dir/fixtures/invalid.conf" ||
        return 1

    jq -e '
        .status == "invalid" and .errors == 3
    ' "$stdout_file" >/dev/null
}

test_duplicate_configuration() {
    expect_status 1 \
        --format json config validate \
        --file "$project_dir/fixtures/duplicate.conf" ||
        return 1

    jq -e '.errors == 1' \
        "$stdout_file" >/dev/null
}

test_missing_configuration() {
    expect_status 3 config validate \
        --file "$workspace/missing.conf"
}

test_filename_with_spaces() {
    local file="$workspace/application settings.conf"

    cp -- "$project_dir/fixtures/valid.conf" "$file" ||
        return 1

    expect_status 0 config validate --file "$file"
}

test_configuration_not_executed() {
    local file="$workspace/expression.conf"
    local marker="$workspace/executed"

    {
        printf 'APP_NAME=$(touch %q)\n' "$marker"
        printf 'ENVIRONMENT=production\n'
        printf 'PORT=8080\n'
        printf 'LOG_LEVEL=INFO\n'
    } > "$file" || return 1

    expect_status 1 config validate --file "$file" ||
        return 1

    [[ ! -e $marker ]]
}

test_report_generation() {
    local report="$workspace/report.json"

    expect_status 0 report generate --output "$report" ||
        return 1

    jq -e '
        .schema_version == 1 and
        (.system | type == "object") and
        (.disk | type == "object")
    ' "$report" >/dev/null
}

test_report_overwrite_protection() {
    local report="$workspace/existing.json"

    printf 'original content\n' > "$report" ||
        return 1

    expect_status 2 report generate --output "$report" ||
        return 1

    grep -Fxq 'original content' "$report"
}

test_report_force() {
    local report="$workspace/replace.json"

    printf 'original content\n' > "$report" ||
        return 1

    expect_status 0 \
        report generate --output "$report" --force ||
        return 1

    jq -e '.schema_version == 1' "$report" >/dev/null
}

test_report_symlink() {
    local protected="$workspace/protected.txt"
    local link="$workspace/linked.json"

    printf 'protected content\n' > "$protected" ||
        return 1

    ln -s "$protected" "$link" || return 1

    expect_status 3 \
        report generate --output "$link" --force ||
        return 1

    grep -Fxq 'protected content' "$protected"
}

test_report_missing_directory() {
    expect_status 3 report generate \
        --output "$workspace/missing/report.json"
}

test_persistent_logging() {
    local logfile="$workspace/application.log"

    expect_status 0 \
        --verbose --log-file "$logfile" system info ||
        return 1

    grep -Fq 'level=DEBUG ' "$logfile"
}

test_unavailable_logging() {
    expect_status 3 \
        --log-file "$workspace/missing/events.log" \
        system info
}

test_alternative_directory() {
    cd /tmp || return 1

    expect_status 0 --format json system info ||
        return 1

    jq -e 'type == "object"' \
        "$stdout_file" >/dev/null
}

test_global_option_placement() {
    expect_status 2 system info --format json
}

test_command_help() {
    expect_status 0 disk check --help || return 1
    grep -Fq -- '--threshold' "$stdout_file"
}

printf 'OPSCTL INTEGRATION VALIDATION\n'
printf '=============================\n\n'

run_test "Application help" test_help
run_test "Application version" test_version
run_test "Missing command" test_missing_command
run_test "Unknown command" test_unknown_command
run_test "Unknown subcommand" test_unknown_subcommand
run_test "Unknown global option" test_unknown_global_option
run_test "Missing option value" test_missing_option_value
run_test "Invalid output format" test_invalid_format
run_test "Conflicting global options" test_conflicting_options
run_test "System text output" test_system_text
run_test "System JSON output" test_system_json
run_test "Output stream separation" test_stream_separation
run_test "Unhealthy filesystem assessment" test_unhealthy_disk
run_test "Invalid threshold" test_invalid_threshold
run_test "Arithmetic input rejection" test_arithmetic_input
run_test "Unavailable filesystem" test_missing_filesystem
run_test "Valid configuration" test_valid_configuration
run_test "Invalid configuration" test_invalid_configuration
run_test "Duplicate configuration" test_duplicate_configuration
run_test "Unavailable configuration" test_missing_configuration
run_test "Filename containing spaces" test_filename_with_spaces
run_test "Configuration not executed" test_configuration_not_executed
run_test "Report generation" test_report_generation
run_test "Report overwrite protection" test_report_overwrite_protection
run_test "Authorized report replacement" test_report_force
run_test "Report symbolic-link rejection" test_report_symlink
run_test "Unavailable report directory" test_report_missing_directory
run_test "Persistent logging" test_persistent_logging
run_test "Unavailable logging destination" test_unavailable_logging
run_test "Alternative working directory" test_alternative_directory
run_test "Global option placement" test_global_option_placement
run_test "Command-specific help" test_command_help

printf '\nPassed: %s\n' "$passed"
printf 'Failed: %s\n' "$failed"
printf 'Evidence directory: %s\n' "$workspace"

if (( failed > 0 )); then
    printf 'VALIDATION FAILED\n'
    exit 1
fi

printf 'VALIDATION PASSED\n'
exit 0
