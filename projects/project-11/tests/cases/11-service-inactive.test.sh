setup() {
    mock_command systemctl <<'EOF'
#!/usr/bin/env bash
printf 'inactive\n'
exit 3
EOF
}

test_main() {
    run_command \
        "$PROJECT_ROOT/subjects/service-probe.sh" \
        example.service || return 99

    assert_status 1
    assert_stdout "UNHEALTHY"
}
