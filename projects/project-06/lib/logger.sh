# Bash in Practice
# Project 05 — Reusable Bash Logging Library
#
# Import this file using source.
# Bash 5.2 or later is required.

# Prevent repeated initialization of library definitions.

if [[ ${_bip_log_loaded-} == 1 ]]; then
    return 0
fi

_bip_log_loaded=1

# Persistent library state.

_bip_log_initialized=0
_bip_log_application=
_bip_log_minimum=20
_bip_log_fd=

# Internal diagnostic function.
#
# Diagnostics are written directly to stderr because
# the logging subsystem itself may be unavailable.

_bip_log_diagnostic() {
    printf 'logger: %s\n' "$1" >&2
}

# Convert a supported severity into a numeric value.

_bip_log_level_number() {
    case ${1-} in
        DEBUG)
            printf '10\n'
            ;;
        INFO)
            printf '20\n'
            ;;
        WARN)
            printf '30\n'
            ;;
        ERROR)
            printf '40\n'
            ;;
        *)
            return 2
            ;;
    esac
}

# Initialize the public logging interface.

log_init() {
    if (( $# < 2 || $# > 3 )); then
        _bip_log_diagnostic \
            'usage: log_init APPLICATION LEVEL [LOG_FILE]'
        return 2
    fi

    if (( _bip_log_initialized == 1 )); then
        _bip_log_diagnostic \
            'logging is already initialized'
        return 2
    fi

    local application=$1
    local level=$2
    local log_file=${3-}
    local minimum

    # Restrict application names to predictable characters.

    if [[ ! $application =~ ^[a-zA-Z0-9][a-zA-Z0-9._-]*$ ]]; then
        _bip_log_diagnostic 'invalid application name'
        return 2
    fi

    # Validate the configured logging threshold.

    if ! minimum=$(_bip_log_level_number "$level"); then
        _bip_log_diagnostic 'invalid logging level'
        return 2
    fi

    # Open the optional persistent logging destination.

    if [[ -n $log_file ]]; then

        # Reject symbolic links and nonregular objects.

        if [[ -L $log_file ||
              ( -e $log_file && ! -f $log_file ) ]]; then

            _bip_log_diagnostic 'unsafe log destination'
            return 1
        fi

        # Allocate an available descriptor and append.

        if ! exec {_bip_log_fd}>>"$log_file"; then
            _bip_log_fd=
            _bip_log_diagnostic 'cannot open log file'
            return 1
        fi
    fi

    # Commit configuration after successful initialization.

    _bip_log_application=$application
    _bip_log_minimum=$minimum
    _bip_log_initialized=1

    return 0
}

# Internal event processing function.

_bip_log_emit() {
    if (( $# != 2 )); then
        _bip_log_diagnostic 'invalid logging arguments'
        return 2
    fi

    if (( _bip_log_initialized != 1 )); then
        _bip_log_diagnostic 'logging is not initialized'
        return 2
    fi

    local level=$1
    local message=$2
    local severity
    local timestamp
    local record
    local result=0

    # Convert the message severity.

    if ! severity=$(_bip_log_level_number "$level"); then
        _bip_log_diagnostic 'unsupported message level'
        return 2
    fi

    # Intentionally filtered messages are successful.

    if (( severity < _bip_log_minimum )); then
        return 0
    fi

    # Generate the event timestamp.

    if ! timestamp=$(date -u '+%Y-%m-%dT%H:%M:%SZ'); then
        _bip_log_diagnostic 'timestamp generation failed'
        return 1
    fi

    # Construct a single physical record.
    #
    # The C locale provides predictable escaping.

    local LC_ALL=C

    if ! printf -v record \
        '%s level=%s app=%s pid=%s message=%q' \
        "$timestamp" \
        "$level" \
        "$_bip_log_application" \
        "$BASHPID" \
        "$message"; then

        _bip_log_diagnostic 'record formatting failed'
        return 1
    fi

    # Attempt persistent logging first.

    if [[ -n $_bip_log_fd ]]; then
        if ! printf '%s\n' "$record" >&"$_bip_log_fd"; then
            _bip_log_diagnostic 'persistent log write failed'
            result=1
        fi
    fi

    # Route the record according to its severity.

    case $level in
        DEBUG|INFO)
            if ! printf '%s\n' "$record"; then
                result=1
            fi
            ;;
        WARN|ERROR)
            if ! printf '%s\n' "$record" >&2; then
                result=1
            fi
            ;;
    esac

    return "$result"
}

# Public logging functions.

log_debug() {
    _bip_log_emit DEBUG "$@"
}

log_info() {
    _bip_log_emit INFO "$@"
}

log_warn() {
    _bip_log_emit WARN "$@"
}

log_error() {
    _bip_log_emit ERROR "$@"
}

# Close the persistent logging resource.

log_close() {
    local result=0

    if (( _bip_log_initialized == 0 )); then
        return 0
    fi

    if [[ -n $_bip_log_fd ]]; then
        if ! exec {_bip_log_fd}>&-; then
            _bip_log_diagnostic 'log descriptor close failed'
            result=1
        fi
    fi

    # Reset persistent configuration.

    _bip_log_fd=
    _bip_log_application=
    _bip_log_minimum=20
    _bip_log_initialized=0

    return "$result"
}
