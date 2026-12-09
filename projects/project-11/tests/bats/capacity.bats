#!/usr/bin/env bats

setup() {
    PROJECT=$(
        cd -P -- "$BATS_TEST_DIRNAME/../.." &&
        pwd -P
    )

    CAPACITY="$PROJECT/subjects/capacity.sh"
}

@test "normal capacity returns OK" {
    run "$CAPACITY" 45 75 90

    [ "$status" -eq 0 ]
    [ "$output" = "OK" ]
}

@test "warning boundary returns WARNING" {
    run "$CAPACITY" 75 75 90

    [ "$status" -eq 1 ]
    [ "$output" = "WARNING" ]
}

@test "critical boundary returns CRITICAL" {
    run "$CAPACITY" 90 75 90

    [ "$status" -eq 1 ]
    [ "$output" = "CRITICAL" ]
}

@test "invalid percentage is rejected" {
    run "$CAPACITY" 101 75 90

    [ "$status" -eq 2 ]
    [[ "$output" == *"Invalid percentage"* ]]
}

@test "invalid threshold ordering is rejected" {
    run "$CAPACITY" 50 90 75

    [ "$status" -eq 2 ]
    [[ "$output" == *"Invalid threshold ordering"* ]]
}

@test "missing arguments are rejected" {
    run "$CAPACITY" 50 75

    [ "$status" -eq 2 ]
    [[ "$output" == *"Usage:"* ]]
}
