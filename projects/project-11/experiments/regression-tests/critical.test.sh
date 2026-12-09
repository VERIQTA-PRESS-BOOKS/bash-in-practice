test_main() {
    run_command \
        "$PROJECT_ROOT/experiments/capacity-defective.sh" \
        90 75 90 || return 99

    assert_status 1
    assert_stdout "CRITICAL"
}
