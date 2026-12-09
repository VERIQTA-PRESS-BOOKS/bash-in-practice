setup() {
    mock_command systemctl <<'EOF'
#!/usr/bin/env bash

printf 'Unable to connect to service manager\n' >&2

exit 1
EOF
}

test_main() {
    run_command \
        "$PROJECT_ROOT/subjects/service-probe.sh" \
        example.service || return 99

    assert_status 3
    assert_stdout ""

    assert_stderr_contains \
        "Service state could not be classified"
}
