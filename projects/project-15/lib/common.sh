#!/usr/bin/env bash

readonly EXIT_OK=0
readonly EXIT_REJECTED=1
readonly EXIT_USAGE=2
readonly EXIT_RESOURCE=3
readonly EXIT_INTERNAL=4
readonly EXIT_ROLLED_BACK=5
readonly EXIT_RECOVERY_FAILED=6
readonly EXIT_LOCKED=7

timestamp() {
    date -u '+%Y-%m-%dT%H:%M:%SZ'
}

error() {
    printf 'ERROR: %s\n' "$*" >&2
}

valid_version() {
    [[ $1 =~ ^[0-9]{1,6}\.[0-9]{1,6}\.[0-9]{1,6}$ ]]
}

require_dependencies() {

    local command_name

    for command_name in \
        jq curl python3 tar gzip sha256sum \
        flock timeout stat mktemp mv ln \
        readlink date sleep cp chmod rm mkdir
    do
        if ! command -v "$command_name" >/dev/null 2>&1; then
            error "Missing dependency: $command_name"
            return "$EXIT_RESOURCE"
        fi
    done
}

write_atomic() {

    local destination=$1
    local content=$2
    local temporary

    temporary=$(mktemp "${destination}.XXXXXXXX") ||
        return 1

    if ! printf '%s\n' "$content" > "$temporary"; then
        rm -f -- "$temporary"
        return 1
    fi

    if ! mv -fT -- "$temporary" "$destination"; then
        rm -f -- "$temporary"
        return 1
    fi
}

event() {

    local state=$1
    local message=$2
    local record

    record=$(
        jq -cn \
            --arg time "$(timestamp)" \
            --arg state "$state" \
            --arg message "$message" \
            '{
                timestamp: $time,
                state: $state,
                message: $message
            }'
    ) || return 1

    printf '%s\n' "$record" >> "$EVENT_FILE" ||
        return 1

    printf '[%s] %s\n' "$state" "$message" >&2
}

current_version() {

    local target
    local version

    [[ -L "$RUNTIME/current" ]] || return 1

    target=$(readlink -- "$RUNTIME/current") ||
        return 1

    [[ $target == releases/* ]] || return 1

    version=${target#releases/}

    valid_version "$version" || return 1

    [[ -d "$RELEASES/$version" ]] || return 1
    [[ ! -L "$RELEASES/$version" ]] || return 1

    printf '%s\n' "$version"
}

load_policy() {

    if [[ ! -f $POLICY || ! -r $POLICY ]]; then
        error "Deployment policy unavailable"
        return "$EXIT_RESOURCE"
    fi

    if ! jq -es '
        def integer_between($low; $high):
            type == "number"
            and floor == .
            and . >= $low
            and . <= $high;

        length == 1
        and (
            .[0]
            | .schema_version == 1
            and (.port | integer_between(1024; 65535))
            and (
                .connect_timeout_seconds
                | integer_between(1; 10)
            )
            and (
                .request_timeout_seconds
                | integer_between(1; 30)
            )
            and (
                .verification_attempts
                | integer_between(1; 60)
            )
            and (
                .verification_interval_seconds
                | integer_between(1; 10)
            )
            and (
                .required_consecutive_successes
                | integer_between(1; 10)
            )
            and (
                .shutdown_timeout_seconds
                | integer_between(1; 30)
            )
            and (
                .maximum_artifact_bytes
                | integer_between(1024; 10485760)
            )
            and (
                .maximum_file_bytes
                | integer_between(1024; 1048576)
            )
            and (
                .required_consecutive_successes
                <= .verification_attempts
            )
        )
    ' "$POLICY" >/dev/null; then

        error "Invalid deployment policy"
        return "$EXIT_USAGE"
    fi

    PORT=$(jq -r '.port' "$POLICY")

    CONNECT_TIMEOUT=$(
        jq -r '.connect_timeout_seconds' "$POLICY"
    )

    REQUEST_TIMEOUT=$(
        jq -r '.request_timeout_seconds' "$POLICY"
    )

    ATTEMPTS=$(
        jq -r '.verification_attempts' "$POLICY"
    )

    INTERVAL=$(
        jq -r '.verification_interval_seconds' "$POLICY"
    )

    REQUIRED_SUCCESSES=$(
        jq -r '.required_consecutive_successes' "$POLICY"
    )

    SHUTDOWN_TIMEOUT=$(
        jq -r '.shutdown_timeout_seconds' "$POLICY"
    )

    MAX_ARTIFACT_BYTES=$(
        jq -r '.maximum_artifact_bytes' "$POLICY"
    )

    MAX_FILE_BYTES=$(
        jq -r '.maximum_file_bytes' "$POLICY"
    )
}
