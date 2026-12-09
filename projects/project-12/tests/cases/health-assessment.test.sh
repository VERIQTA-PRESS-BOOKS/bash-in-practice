setup() {
    P12="${P12_ROOT:-$HOME/bash-in-practice/projects/project-12}"

    HEALTHCTL="$P12/bin/healthctl"

    if [[ ! -x $HEALTHCTL ||
          ! -d $P12/fixtures/healthy ||
          ! -d $P12/fixtures/critical ]]
    then
        AVAILABLE=false
        return 0
    fi

    AVAILABLE=true
}

test_main() {
    if [[ $AVAILABLE == false ]]; then
        skip_test "Project 12 resources unavailable"
        return 77
    fi

    run_command \
        "$HEALTHCTL" assess \
        --fixture "$P12/fixtures/healthy" \
        --format json ||
        return 99

    assert_status 0

    local healthy_report=$RUN_STDOUT_FILE

    run_command jq -e '
        .overall == "OK" and
        .summary.ok == 11
    ' "$healthy_report" ||
        return 99

    assert_status 0

    run_command \
        "$HEALTHCTL" assess \
        --fixture "$P12/fixtures/critical" \
        --format json ||
        return 99

    assert_status 2

    local critical_report=$RUN_STDOUT_FILE

    run_command jq -e '
        .overall == "CRITICAL" and
        .summary.critical == 11
    ' "$critical_report" ||
        return 99

    assert_status 0
}
