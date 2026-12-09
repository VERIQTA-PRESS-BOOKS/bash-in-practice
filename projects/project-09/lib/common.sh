#!/usr/bin/env bash

readonly EXIT_OK=0
readonly EXIT_TASK_FAILURE=1
readonly EXIT_USAGE=2
readonly EXIT_RESOURCE=3
readonly EXIT_INTERNAL=4

diagnostic() {
    local level=$1
    shift

    printf '[%s] %s: %s\n' \
        "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" \
        "$level" \
        "$*" >&2
}

require_dependencies() {
    local dependency

    for dependency in \
        jq timeout date mktemp mkdir \
        mv cat sleep
    do
        if ! command -v "$dependency" >/dev/null 2>&1; then
            diagnostic ERROR \
                "Required dependency unavailable: $dependency"

            return "$EXIT_RESOURCE"
        fi
    done
}

epoch_ms() {
    date '+%s%3N'
}

utc_timestamp() {
    date -u '+%Y-%m-%dT%H:%M:%SZ'
}

valid_job_count() {
    local value=$1

    [[ $value =~ ^[1-9][0-9]?$ ]] ||
        return 1

    (( value >= 1 && value <= 64 ))
}
