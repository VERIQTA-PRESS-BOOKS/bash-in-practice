setup() {
    cp -- \
        "$PROJECT_ROOT/fixtures/capacity.txt" \
        "$TEST_WORK/input.txt"
}

test_main() {
    local usage
    local expected
    local expected_status

    assert_file_exists "$TEST_WORK/input.txt"

    while IFS='|' read -r usage expected expected_status
    do
        run_command \
            "$PROJECT_ROOT/subjects/capacity.sh" \
            "$usage" 75 90 || return 99

        assert_status "$expected_status"
        assert_stdout "$expected"

    done < "$TEST_WORK/input.txt"

    return 0
}

teardown() {
    rm -f -- "$TEST_WORK/input.txt"
}
