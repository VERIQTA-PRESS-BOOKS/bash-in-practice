# Bash in Practice
# Project 06 — Shared application utilities

readonly EXIT_SUCCESS=0
readonly EXIT_UNHEALTHY=1
readonly EXIT_USAGE=2
readonly EXIT_RESOURCE=3
readonly EXIT_INTERNAL=4

# Report an application error.

cli_error() {
    printf 'opsctl: %s\n' "$1" >&2
}

# Verify that a required command is available.

require_command() {
    if ! command -v "$1" >/dev/null 2>&1; then
        cli_error "Required command unavailable: $1"
        return "$EXIT_RESOURCE"
    fi

    return 0
}

# Validate a percentage between 0 and 100.

validate_percentage() {
    [[ ${1-} =~ ^(0|[1-9][0-9]?|100)$ ]]
}

# Validate a readable regular file.

validate_readable_file() {
    [[ -f ${1-} && -r ${1-} ]]
}

# Redirect logging events to standard error.

app_log() {
    if (( $# != 2 )); then
        cli_error "Invalid internal logging arguments"
        return "$EXIT_INTERNAL"
    fi

    local level=$1
    local message=$2
    local result

    case $level in
        DEBUG)
            log_debug "$message" >&2
            ;;
        INFO)
            log_info "$message" >&2
            ;;
        WARN)
            log_warn "$message" >&2
            ;;
        ERROR)
            log_error "$message" >&2
            ;;
        *)
            cli_error "Unsupported internal logging level"
            return "$EXIT_INTERNAL"
            ;;
    esac

    result=$?

    if (( result != 0 )); then
        cli_error "Logging operation failed"
        return "$EXIT_INTERNAL"
    fi

    return 0
}

# Determine whether an option has an available value.

require_option_value() {
    if (( $# < 2 )); then
        cli_error "Missing value for $1"
        return "$EXIT_USAGE"
    fi

    if [[ -z $2 || $2 == -* ]]; then
        cli_error "Invalid or missing value for $1"
        return "$EXIT_USAGE"
    fi

    return 0
}
