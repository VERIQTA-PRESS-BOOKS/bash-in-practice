test_main() {
    local argument='application log [01].txt'

    run_command printf '%s\n' "$argument" ||
        return 99

    assert_status 0
    assert_stdout "$argument"
}
