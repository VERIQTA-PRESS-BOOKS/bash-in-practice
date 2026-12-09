test_main() {
    assert_equal "correct" "correct"
}

teardown() {
    printf 'Controlled teardown failure\n' >&2
    return 1
}
