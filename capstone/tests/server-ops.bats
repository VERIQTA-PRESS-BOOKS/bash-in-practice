#!/usr/bin/env bats

setup() {
    PROJECT_DIR="$BATS_TEST_DIRNAME/.."

    source "$PROJECT_DIR/lib/common.sh"
}

@test "validate_percentage accepts zero" {
    run validate_percentage 0

    [ "$status" -eq 0 ]
}

@test "validate_percentage accepts 100" {
    run validate_percentage 100

    [ "$status" -eq 0 ]
}

@test "validate_percentage accepts 85" {
    run validate_percentage 85

    [ "$status" -eq 0 ]
}

@test "validate_percentage rejects negative value" {
    run validate_percentage -1

    [ "$status" -ne 0 ]
}

@test "validate_percentage rejects 101" {
    run validate_percentage 101

    [ "$status" -ne 0 ]
}

@test "validate_percentage rejects text" {
    run validate_percentage abc

    [ "$status" -ne 0 ]
}

@test "validate_percentage rejects empty input" {
    run validate_percentage ""

    [ "$status" -ne 0 ]
}

@test "validate_port accepts 22" {
    run validate_port 22

    [ "$status" -eq 0 ]
}

@test "validate_port accepts 443" {
    run validate_port 443

    [ "$status" -eq 0 ]
}

@test "validate_port accepts 65535" {
    run validate_port 65535

    [ "$status" -eq 0 ]
}

@test "validate_port rejects zero" {
    run validate_port 0

    [ "$status" -ne 0 ]
}

@test "validate_port rejects 65536" {
    run validate_port 65536

    [ "$status" -ne 0 ]
}

@test "validate_port rejects text" {
    run validate_port http

    [ "$status" -ne 0 ]
}

@test "require_command accepts bash" {
    run require_command bash

    [ "$status" -eq 0 ]
}

@test "require_command rejects missing command" {
    run require_command \
        definitely_not_a_real_command_12345

    [ "$status" -ne 0 ]
}
