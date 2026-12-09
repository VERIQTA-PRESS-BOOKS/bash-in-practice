setup() {
    mock_command systemctl <<'EOF'
#!/usr/bin/env bash
printf 'activating\n'
exit 0
EOF
}

test_main() {
    run_command \
        "$PROJECT_ROOT/subjects/service-probe.sh" \
        example.service || return 99

    assert_status 3
    assert_stdout ""
}
