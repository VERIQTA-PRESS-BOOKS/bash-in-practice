test_main() {
    run_command \
        "$PROJECT_ROOT/subjects/capacity.sh" \
        50 75 || return 99

    assert_status 2
    assert_stderr_contains "Usage:"
    assert_stdout ""
}
