#!/usr/bin/env bash

readonly EXIT_OK=0
readonly EXIT_INVALID=1
readonly EXIT_USAGE=2
readonly EXIT_RESOURCE=3
readonly EXIT_INTERNAL=4
readonly EXIT_ALERT=5

diagnostic() {
    local level=$1
    shift

    printf 'logctl: %s: %s\n' "$level" "$*" >&2
}

require_dependencies() {
    local utility

    for utility in jq gzip cat mktemp rm date
    do
        if ! command -v "$utility" >/dev/null 2>&1; then
            diagnostic ERROR \
                "Required utility unavailable: $utility"

            return "$EXIT_RESOURCE"
        fi
    done
}

parse_timestamp() {
    local value=$1
    local epoch
    local canonical

    if [[ ! $value =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ]]; then
        return "$EXIT_USAGE"
    fi

    epoch=$(date -u -d "$value" +%s 2>/dev/null) ||
        return "$EXIT_USAGE"

    canonical=$(
        date -u -d "@$epoch" '+%Y-%m-%dT%H:%M:%SZ'
    ) || return "$EXIT_USAGE"

    [[ $canonical == "$value" ]] ||
        return "$EXIT_USAGE"

    printf '%s\n' "$epoch"
}

validate_thresholds() {
    local file=$1

    if [[ ! -f $file || ! -r $file ]]; then
        diagnostic ERROR "Threshold configuration unavailable"
        return "$EXIT_RESOURCE"
    fi

    if ! jq -es '
        def integer_between($low; $high):
            type == "number" and
            . == floor and
            . >= $low and
            . <= $high;

        length == 1 and
        (.[0] |
            type == "object" and
            (.minimum_requests |
                integer_between(1; 1000000)) and
            (.failure_rate_percent |
                type == "number" and . > 0 and . <= 100) and
            (.p95_latency_ms |
                integer_between(1; 86400000)) and
            (.authentication_failures |
                integer_between(1; 1000000)) and
            (.window_seconds |
                integer_between(1; 86400)) and
            (.error_burst_count |
                integer_between(1; 1000000))
        )
    ' "$file" >/dev/null; then

        diagnostic ERROR "Invalid threshold configuration"
        return "$EXIT_USAGE"
    fi
}
