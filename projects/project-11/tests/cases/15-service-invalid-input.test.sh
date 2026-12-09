setup() {
    export MOCK_MARKER="$TEST_WORK/mock-called"

    mock_command systemctl <<'EOF'
#!/usr/bin/env bash

: > "$MOCK_MARKER"

printf 'active\n'
exit 0
EOF
}

test_main() {
    run_command \
        "$PROJECT_ROOT/subjects/service-probe.sh" \
        '--invalid-option' || return 99

    assert_status 2

    assert_stderr_contains \
        "Invalid service name"

    assert_file_absent "$MOCK_MARKER"
}
