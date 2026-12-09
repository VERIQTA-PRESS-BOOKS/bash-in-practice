setup() {
    P10="${P10_ROOT:-$HOME/bash-in-practice/projects/project-10}"

    CONFIGCTL="$P10/bin/configctl"
    POLICY="$P10/policies/production.json"
    FIXTURE="$P10/fixtures/create-lab.sh"

    LAB="$TEST_WORK/lab"

    if [[ ! -x $CONFIGCTL ||
          ! -x $FIXTURE ||
          ! -f $POLICY ]]; then

        AVAILABLE=false
        return 0
    fi

    AVAILABLE=true

    "$FIXTURE" "$LAB"
}

test_main() {
    if [[ $AVAILABLE == false ]]; then
        skip_test "Project 10 resources unavailable"
        return 77
    fi

    run_command \
        "$CONFIGCTL" scan "$POLICY" "$LAB" ||
        return 99

    assert_status 0

    run_command jq -e '
        .summary.total == 12 and
        .summary.passed == 12 and
        .summary.failed == 0 and
        .summary.errors == 0
    ' "$RUN_STDOUT_FILE" ||
        return 99

    assert_status 0

    chmod 0644 "$LAB/security/credentials.conf" ||
        return 99

    run_command \
        "$CONFIGCTL" scan "$POLICY" "$LAB" ||
        return 99

    assert_status 1

    run_command jq -e '
        any(
            .results[];
            .id == "SEC-002" and
            .state == "FAIL"
        )
    ' "$RUN_STDOUT_FILE" ||
        return 99

    assert_status 0
}
