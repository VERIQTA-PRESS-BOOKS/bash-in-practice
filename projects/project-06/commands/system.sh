# Bash in Practice
# Project 06 — System information module

collect_system_json() {
    local host
    local kernel
    local architecture
    local current_user
    local timestamp

    require_command jq || return "$?"

    host=$(hostname) || return "$EXIT_RESOURCE"

    kernel=$(uname -r) || return "$EXIT_RESOURCE"

    architecture=$(uname -m) || return "$EXIT_RESOURCE"

    current_user=$(id -un) || return "$EXIT_RESOURCE"

    timestamp=$(date -u '+%Y-%m-%dT%H:%M:%SZ') ||
        return "$EXIT_INTERNAL"

    jq -n \
        --arg hostname "$host" \
        --arg kernel "$kernel" \
        --arg architecture "$architecture" \
        --arg user "$current_user" \
        --arg timestamp "$timestamp" \
        '{
            hostname: $hostname,
            kernel: $kernel,
            architecture: $architecture,
            user: $user,
            timestamp: $timestamp
        }' || return "$EXIT_INTERNAL"
}

command_system() {
    local subcommand=${1-}
    local result

    if [[ $subcommand == -h || $subcommand == --help ]]; then
        show_system_help
        return "$?"
    fi

    if [[ $subcommand != info ]]; then
        cli_error "Expected subcommand: system info"
        return "$EXIT_USAGE"
    fi

    shift

    if (( $# == 1 )) &&
       [[ $1 == -h || $1 == --help ]]; then

        show_system_help
        return "$?"
    fi

    if (( $# != 0 )); then
        cli_error "Unexpected arguments for system info"
        return "$EXIT_USAGE"
    fi

    app_log DEBUG "Collecting system information" ||
        return "$?"

    result=$(collect_system_json) || return "$?"

    case $OUTPUT_FORMAT in
        json)
            printf '%s\n' "$result" ||
                return "$EXIT_INTERNAL"
            ;;
        text)
            jq -r '
                "Hostname: \(.hostname)",
                "Kernel: \(.kernel)",
                "Architecture: \(.architecture)",
                "User: \(.user)",
                "Collected: \(.timestamp)"
            ' <<< "$result" || return "$EXIT_INTERNAL"
            ;;
    esac

    return "$EXIT_SUCCESS"
}
