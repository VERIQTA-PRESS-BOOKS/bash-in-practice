test_main() {
    printf 'private test data\n' > "$TEST_WORK/marker"

    assert_file_exists "$TEST_WORK/marker"
}
