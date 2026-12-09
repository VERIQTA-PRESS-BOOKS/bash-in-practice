test_main() {
    run_command \
        "$PROJECT_ROOT/subjects/capacity.sh" \
        75 75 90 || return 99

    assert_status 1
    assert_stdout "WARNING"
}
