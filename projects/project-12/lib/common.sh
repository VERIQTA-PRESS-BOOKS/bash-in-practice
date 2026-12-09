#!/usr/bin/env bash

diagnostic() {
    printf 'healthctl: %s\n' "$*" >&2
}

fatal() {
    local status=$1

    shift

    diagnostic "$@"
    exit "$status"
}

is_number() {
    [[ ${1-} =~ ^[0-9]+([.][0-9]+)?$ ]]
}

emit_result() {
    local id=$1
    local target=$2
    local state=$3
    local value=$4
    local unit=$5
    local warning=$6
    local critical=$7
    local message=$8

    jq -cn \
        --arg id "$id" \
        --arg target "$target" \
        --arg state "$state" \
        --argjson value "$value" \
        --arg unit "$unit" \
        --argjson warning "$warning" \
        --argjson critical "$critical" \
        --arg message "$message" \
        '{
            id: $id,
            target: $target,
            state: $state,
            value: $value,
            unit: $unit,
            warning: $warning,
            critical: $critical,
            message: $message
        }' >> "$RESULTS_FILE" ||
        fatal 5 "Cannot record assessment result"
}

emit_unknown() {
    emit_result \
        "$1" "$2" UNKNOWN null \
        "$3" null null "$4"
}

emit_skipped() {
    emit_result \
        "$1" "$2" SKIPPED null \
        "$3" null null "$4"
}

evaluate_high() {
    local id=$1
    local target=$2
    local value=$3
    local unit=$4
    local message=$5

    local warning
    local critical
    local state

    if ! is_number "$value"; then
        emit_unknown \
            "$id" "$target" "$unit" \
            "Invalid numeric measurement"
        return
    fi

    warning=$(
        jq -er \
            --arg id "$id" \
            '.thresholds[$id].warning' \
            "$POLICY"
    ) || fatal 5 "Cannot retrieve warning threshold"

    critical=$(
        jq -er \
            --arg id "$id" \
            '.thresholds[$id].critical' \
            "$POLICY"
    ) || fatal 5 "Cannot retrieve critical threshold"

    state=$(
        awk \
            -v value="$value" \
            -v warning="$warning" \
            -v critical="$critical" '
            BEGIN {
                if (value >= critical)
                    print "CRITICAL"
                else if (value >= warning)
                    print "WARNING"
                else
                    print "OK"
            }
        '
    ) || fatal 5 "Threshold evaluation failed"

    emit_result \
        "$id" "$target" "$state" \
        "$value" "$unit" \
        "$warning" "$critical" "$message"
}
