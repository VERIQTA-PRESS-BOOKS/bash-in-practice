setup() {
    P13="${P13_ROOT:-$HOME/bash-in-practice/projects/project-13}"

    APP="$P13/bin/auditctl"
    FIXTURES="$P13/fixtures/baseline"

    if [[ ! -x $APP ||
          ! -d $FIXTURES ]]
    then
        AVAILABLE=false
        return 0
    fi

    AVAILABLE=true
}

test_main() {
    if [[ $AVAILABLE == false ]]; then
        skip_test "Project 13 resources unavailable"
        return 77
    fi

    run_command \
        "$APP" run \
        --inventory "$FIXTURES/servers.json" \
        --fixture "$FIXTURES" \
        --jobs 2 ||
        return 99

    assert_status 1

    local report=$RUN_STDOUT_FILE

    run_command jq -e '
        .overall == "NONCOMPLIANT" and
        .complete == false and
        .summary.total == 7 and
        .summary.collected == 3 and
        .summary.collection_failed == 4
    ' "$report" ||
        return 99

    assert_status 0
}
