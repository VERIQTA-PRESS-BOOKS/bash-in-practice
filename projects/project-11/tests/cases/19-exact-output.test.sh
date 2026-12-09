test_main() {
    printf 'first line\n\n' > "$TEST_WORK/expected"

    run_command printf 'first line\n\n' ||
        return 99

    assert_status 0

    assert_file_equal \
        "$TEST_WORK/expected" \
        "$RUN_STDOUT_FILE"
}
