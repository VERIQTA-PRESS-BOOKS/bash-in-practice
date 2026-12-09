setup() {
    printf 'Controlled setup failure\n' >&2
    return 1
}

test_main() {
    assert_equal "should not execute" "unexpected"
}
