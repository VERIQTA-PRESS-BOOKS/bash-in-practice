test_main() {
    source "$PROJECT_ROOT/subjects/capacity.sh" ||
        return 99

    run_command valid_percentage 100 ||
        return 99

    assert_status 0

    run_command valid_percentage 101 ||
        return 99

    assert_status 1

    run_command valid_percentage abc ||
        return 99

    assert_status 1
}
