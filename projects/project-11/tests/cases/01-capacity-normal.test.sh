test_main() {
    run_command \
        "$PROJECT_ROOT/subjects/capacity.sh" \
        45 75 90 || return 99

    assert_status 0
    assert_stdout "OK"
    assert_equal "" "$RUN_STDERR"
}
