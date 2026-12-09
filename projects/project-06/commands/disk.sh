# Bash in Practice
# Project 06 — Filesystem assessment module

collect_disk_json() {
    local path=$1
    local threshold=$2
    local raw
    local usage
    local state

    require_command df || return "$?"
    require_command awk || return "$?"
    require_command jq || return "$?"

    if [[ ! -e $path ]]; then
        cli_error "Filesystem path unavailable: $path"
        return "$EXIT_RESOURCE"
    fi

    raw=$(LC_ALL=C df -P -- "$path") ||
        return "$EXIT_RESOURCE"

    usage=$(
        awk 'NR == 2 {print $5}' <<< "$raw"
    ) || return "$EXIT_INTERNAL"

    usage=${usage%\%}

    # Some filesystems can report utilization above 100%.

    if [[ ! $usage =~ ^[0-9]{1,6}$ ]]; then
        cli_error "Unexpected filesystem utilization"
        return "$EXIT_INTERNAL"
    fi

    usage=$((10#$usage))

    if (( usage >= threshold )); then
        state=unhealthy
    else
        state=healthy
    fi

    jq -n \
        --arg path "$path" \
        --argjson usage "$usage" \
        --argjson threshold "$threshold" \
        --arg state "$state" \
        '{
            path: $path,
            usage_percent: $usage,
            threshold_percent: $threshold,
            status: $state
        }' || return "$EXIT_INTERNAL"
}

command_disk() {
    local subcommand=${1-}
    local path=/
    local threshold=80
    local result
    local state

    if [[ $subcommand == -h || $subcommand == --help ]]; then
        show_disk_help
        return "$?"
    fi

    if [[ $subcommand != check ]]; then
        cli_error "Expected subcommand: disk check"
        return "$EXIT_USAGE"
    fi

    shift

    while (( $# > 0 ))
    do
        case $1 in
            -p|--path)
                require_option_value "$@" || return "$?"
                path=$2
                shift 2
                ;;
            -t|--threshold)
                require_option_value "$@" || return "$?"
                threshold=$2
                shift 2
                ;;
            -h|--help)
                show_disk_help
                return "$?"
                ;;
            *)
                cli_error "Unknown disk option: $1"
                return "$EXIT_USAGE"
                ;;
        esac
    done

    if ! validate_percentage "$threshold"; then
        cli_error "Threshold must be an integer from 0 to 100"
        return "$EXIT_USAGE"
    fi

    app_log DEBUG "Assessing filesystem: $path" ||
        return "$?"

    result=$(collect_disk_json "$path" "$threshold") ||
        return "$?"

    state=$(jq -er '.status' <<< "$result") ||
        return "$EXIT_INTERNAL"

    case $OUTPUT_FORMAT in
        json)
            printf '%s\n' "$result" ||
                return "$EXIT_INTERNAL"
            ;;
        text)
            jq -r '
                "Path: \(.path)",
                "Utilization: \(.usage_percent)%",
                "Threshold: \(.threshold_percent)%",
                "Status: \(.status)"
            ' <<< "$result" || return "$EXIT_INTERNAL"
            ;;
    esac

    if [[ $state == unhealthy ]]; then
        app_log WARN "Filesystem threshold reached" ||
            return "$?"

        return "$EXIT_UNHEALTHY"
    fi

    return "$EXIT_SUCCESS"
}
