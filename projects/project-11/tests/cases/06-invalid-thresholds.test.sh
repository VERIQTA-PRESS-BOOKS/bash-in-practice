test_main() {
    run_command \
        "$PROJECT_ROOT/subjects/capacity.sh" \
        50 90 75 || return 99

    assert_status 2

    assert_stderr_contains \
        "Invalid threshold ordering"

    run_command \
        "$PROJECT_ROOT/subjects/capacity.sh" \
        50 75 75 || return 99

    assert_status 2

    assert_stderr_contains \
        "Invalid threshold ordering"
}
