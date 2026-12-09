setup() {
    mock_command systemctl <<'EOF'
#!/usr/bin/env bash

[[ $# == 3 &&
   $1 == is-active &&
   $2 == -- &&
   $3 == example.service ]] || exit 2

printf 'active\n'
exit 0
EOF
}

test_main() {
    run_command \
        "$PROJECT_ROOT/subjects/service-probe.sh" \
        example.service || return 99

    assert_status 0
    assert_stdout "HEALTHY"
    assert_equal "" "$RUN_STDERR"
}
