#!/usr/bin/env bash

readonly EXIT_OK=0
readonly EXIT_CHECK_FAILED=1
readonly EXIT_USAGE=2
readonly EXIT_DEPENDENCY=3
readonly EXIT_CONFIG=4
readonly EXIT_RUNTIME=5

debug=0
dry_run=0

timestamp() {
    date '+%Y-%m-%dT%H:%M:%S%z'
}

log_info() {
    printf '%s [INFO] %s\n' "$(timestamp)" "$*" >&2
}

log_warn() {
    printf '%s [WARN] %s\n' "$(timestamp)" "$*" >&2
}

log_error() {
    printf '%s [ERROR] %s\n' "$(timestamp)" "$*" >&2
}

log_debug() {
    if (( debug )); then
        printf '%s [DEBUG] %s\n' "$(timestamp)" "$*" >&2
    fi
}

require_command() {
    local command_name="$1"

    if ! command -v "$command_name" >/dev/null 2>&1; then
        log_error "Required command missing: $command_name"
        return 1
    fi
}

validate_percentage() {
    local value="$1"

    [[ "$value" =~ ^[0-9]{1,3}$ ]] || return 1

    (( 10#$value <= 100 ))
}

validate_port() {
    local port="$1"

    [[ "$port" =~ ^[0-9]{1,5}$ ]] || return 1

    (( 10#$port >= 1 && 10#$port <= 65535 ))
}

retry_with_backoff() {
    local max_attempts="$1"
    shift

    local attempt=1
    local delay=1

    while (( attempt <= max_attempts )); do
        if "$@"; then
            return 0
        fi

        if (( attempt == max_attempts )); then
            break
        fi

        log_warn \
            "Attempt $attempt failed. Retrying in ${delay}s."

        sleep "$delay"

        delay=$((delay * 2))

        if (( delay > 16 )); then
            delay=16
        fi

        ((attempt++))
    done

    return 1
}

run_mutation() {
    if (( dry_run )); then
        printf '%s [DRY RUN]' "$(timestamp)"

        printf ' %q' "$@"

        printf '\n'

        return 0
    fi

    "$@"
}
