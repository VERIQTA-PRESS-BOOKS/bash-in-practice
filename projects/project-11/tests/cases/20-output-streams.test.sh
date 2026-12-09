test_main() {
    run_command bash -c '
        printf "application data\n"
        printf "diagnostic message\n" >&2
        exit 7
    ' || return 99

    assert_status 7
    assert_stdout "application data"

    assert_equal \
        "diagnostic message" \
        "$RUN_STDERR"
}
