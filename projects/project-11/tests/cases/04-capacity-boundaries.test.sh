test_main() {
    local usage
    local expected
    local expected_status

    while IFS='|' read -r usage expected expected_status
    do
        run_command \
            "$PROJECT_ROOT/subjects/capacity.sh" \
            "$usage" 75 90 || return 99

        assert_equal \
            "$expected_status" \
            "$RUN_STATUS" \
            "Exit status at usage=$usage"

        assert_equal \
            "$expected" \
            "$RUN_STDOUT" \
            "Classification at usage=$usage"

    done <<'EOF'
0|OK|0
74|OK|0
75|WARNING|1
76|WARNING|1
89|WARNING|1
90|CRITICAL|1
91|CRITICAL|1
100|CRITICAL|1
EOF

    return 0
}
