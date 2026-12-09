#!/usr/bin/env bash

readonly EXIT_OK=0
readonly EXIT_INTEGRITY=1
readonly EXIT_USAGE=2
readonly EXIT_RESOURCE=3
readonly EXIT_INTERNAL=4
readonly EXIT_LOCKED=5

RETENTION_DAYS=7
MIN_BACKUPS=3
LOCK_TIMEOUT=5

log_event() {
    local level=$1
    local message=$2
    local timestamp
    local record

    timestamp=$(date -u '+%Y-%m-%dT%H:%M:%SZ') ||
        return "$EXIT_INTERNAL"

    printf -v record \
        '%s level=%s pid=%s message=%q' \
        "$timestamp" "$level" "$$" "$message"

    printf '%s\n' "$record" >&2

    printf '%s\n' "$record" >> "$LOG_FILE" ||
        return "$EXIT_INTERNAL"
}

fail() {
    local status=$1
    shift

    log_event ERROR "$*" || :

    return "$status"
}

require_dependencies() {
    local utility

    for utility in \
        tar gzip sha256sum find sort flock jq \
        mktemp stat date diff cmp mv rm chmod \
        mkdir dirname readlink cp
    do
        if ! command -v "$utility" >/dev/null 2>&1; then
            fail "$EXIT_RESOURCE" \
                "Required utility unavailable: $utility"

            return "$?"
        fi
    done
}

load_config() {
    local line
    local key
    local value
    local -A seen=()

    if [[ ! -f $CONFIG_FILE || ! -r $CONFIG_FILE ]]; then
        fail "$EXIT_RESOURCE" "Configuration unavailable"
        return "$?"
    fi

    while IFS= read -r line || [[ -n $line ]]
    do
        line=${line%$'\r'}

        if [[ $line =~ ^[[:space:]]*$ ||
              $line =~ ^[[:space:]]*# ]]; then
            continue
        fi

        if [[ ! $line =~ ^[A-Z_]+=(0|[1-9][0-9]{0,3})$ ]]; then
            fail "$EXIT_USAGE" "Invalid configuration syntax"
            return "$?"
        fi

        key=${line%%=*}
        value=${line#*=}

        if [[ ${seen[$key]+present} ]]; then
            fail "$EXIT_USAGE" \
                "Duplicate configuration key: $key"

            return "$?"
        fi

        seen["$key"]=1

        case $key in
            RETENTION_DAYS)
                if (( value < 1 || value > 3650 )); then
                    return "$EXIT_USAGE"
                fi

                RETENTION_DAYS=$value
                ;;

            MIN_BACKUPS)
                if (( value < 1 || value > 1000 )); then
                    return "$EXIT_USAGE"
                fi

                MIN_BACKUPS=$value
                ;;

            LOCK_TIMEOUT)
                if (( value > 300 )); then
                    return "$EXIT_USAGE"
                fi

                LOCK_TIMEOUT=$value
                ;;

            *)
                fail "$EXIT_USAGE" \
                    "Unknown configuration key: $key"

                return "$?"
                ;;
        esac

    done < "$CONFIG_FILE" || return "$EXIT_RESOURCE"
}

valid_backup_id() {
    [[ ${1-} =~ ^backup-[0-9]{8}T[0-9]{6}Z-[a-zA-Z0-9]{8}$ ]]
}

require_backup() {
    local id=$1

    if ! valid_backup_id "$id"; then
        fail "$EXIT_USAGE" "Invalid backup identifier"
        return "$?"
    fi

    if [[ ! -d $REPOSITORY/$id ||
          -L $REPOSITORY/$id ]]; then

        fail "$EXIT_RESOURCE" "Backup unavailable: $id"
        return "$?"
    fi
}

acquire_repository_lock() {
    exec 9>> "$REPOSITORY/.backupctl.lock" ||
        return "$EXIT_RESOURCE"

    if ! flock -x -w "$LOCK_TIMEOUT" 9; then
        fail "$EXIT_LOCKED" "Repository lock unavailable"
        return "$?"
    fi
}

backup_inventory() (
    local directory
    local id

    shopt -s nullglob

    for directory in "$REPOSITORY"/backup-*
    do
        [[ -d $directory && ! -L $directory ]] ||
            continue

        id=${directory##*/}

        valid_backup_id "$id" || continue

        printf '%s\n' "$id"
    done
)
