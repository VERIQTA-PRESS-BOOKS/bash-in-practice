#!/usr/bin/env bash

setup() {
    PROJECT14_ROOT="$HOME/bash-in-practice/projects/project-14"

    APIMON="$PROJECT14_ROOT/bin/apimon"

    export APIMON_LAB_TOKEN='lab-demo-token'
}

test_main() {
    if ! curl --disable \
        --noproxy '*' \
        --silent \
        --show-error \
        --fail \
        --max-time 2 \
        http://127.0.0.1:8080/healthy \
        >/dev/null 2>&1
    then
        skip_test "API fixture server unavailable"

        return 77
    fi

    run_command "$APIMON" check inventory ||
        return 99

    assert_status 0 || return 1

    jq -e '
        .state == "HEALTHY"
        and .http_status == 200
        and .complete == true
    ' "$RUN_STDOUT_FILE" >/dev/null ||
        return 1

    run_command "$APIMON" check orders ||
        return 99

    assert_status 2 || return 1

    jq -e '
        .state == "UNHEALTHY"
        and .http_status == 200
        and .reason == "application_health_failed"
    ' "$RUN_STDOUT_FILE" >/dev/null ||
        return 1

    return 0
}
