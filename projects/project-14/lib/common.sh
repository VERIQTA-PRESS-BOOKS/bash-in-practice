#!/usr/bin/env bash

readonly APIMON_VERSION="1.0.0"

readonly EXIT_HEALTHY=0
readonly EXIT_DEGRADED=1
readonly EXIT_UNHEALTHY=2
readonly EXIT_UNKNOWN=3
readonly EXIT_USAGE=4
readonly EXIT_INTERNAL=5

error_message() {
    printf 'apimon: %s\n' "$*" >&2
}

require_dependencies() {
    local dependency

    for dependency in \
        bash curl jq mktemp date awk \
        sleep wc rm mv mkdir chmod \
        cat cp dirname flock stat \
        find sort timeout ln
    do
        if ! command -v "$dependency" \
            >/dev/null 2>&1
        then
            error_message \
                "Required dependency missing: $dependency"

            return "$EXIT_INTERNAL"
        fi
    done

    return 0
}

utc_timestamp() {
    date -u '+%Y-%m-%dT%H:%M:%SZ'
}

seconds_to_milliseconds() {
    local seconds=$1

    LC_ALL=C awk \
        -v seconds="$seconds" \
        'BEGIN {
            printf "%.0f\n", seconds * 1000
        }'
}

state_to_exit_status() {
    case "$1" in
        HEALTHY)
            return "$EXIT_HEALTHY"
            ;;
        DEGRADED)
            return "$EXIT_DEGRADED"
            ;;
        UNHEALTHY)
            return "$EXIT_UNHEALTHY"
            ;;
        UNKNOWN)
            return "$EXIT_UNKNOWN"
            ;;
        *)
            return "$EXIT_INTERNAL"
            ;;
    esac
}

validate_concurrency() {
    local jobs=$1

    [[ "$jobs" =~ ^([1-9]|1[0-6])$ ]]
}

prepare_report_root() {
    local directory=$1
    local owner mode

    if [[ -L "$directory" ]]; then
        error_message \
            "Report root must not be a symbolic link"

        return "$EXIT_INTERNAL"
    fi

    if [[ ! -e "$directory" ]]; then
        mkdir -m 700 -- "$directory" ||
            return "$EXIT_INTERNAL"
    fi

    if [[ ! -d "$directory" ||
          ! -O "$directory" ||
          ! -w "$directory" ]]
    then
        error_message \
            "Report root is not a writable owned directory"

        return "$EXIT_INTERNAL"
    fi

    owner=$(stat -c '%u' -- "$directory") ||
        return "$EXIT_INTERNAL"

    mode=$(stat -c '%a' -- "$directory") ||
        return "$EXIT_INTERNAL"

    if [[ "$owner" != "$EUID" ]]; then
        return "$EXIT_INTERNAL"
    fi

    if [[ "$mode" != "700" ]]; then
        chmod 700 -- "$directory" ||
            return "$EXIT_INTERNAL"
    fi

    return 0
}
