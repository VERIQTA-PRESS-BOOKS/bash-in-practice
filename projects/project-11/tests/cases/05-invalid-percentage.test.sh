test_main() {
    local input

    for input in \
        "" \
        "-1" \
        "101" \
        "abc" \
        "08" \
        "1.5" \
        "50%"
    do
        run_command \
            "$PROJECT_ROOT/subjects/capacity.sh" \
            "$input" 75 90 || return 99

        assert_status 2
        assert_stderr_contains "Invalid percentage"
        assert_stdout ""
    done

    return 0
}
