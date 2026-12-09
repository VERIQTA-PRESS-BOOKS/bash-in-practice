# Bash in Practice
# Project 06 — Infrastructure report generation

command_report() (
    local subcommand=${1-}
    local output=
    local force=0
    local directory
    local system_data
    local disk_data
    local temporary=

    # Cleanup is isolated within this function's subshell.

    trap '
        if [[ -n $temporary ]]; then
            rm -f -- "$temporary"
        fi
    ' EXIT

    trap 'exit 130' INT
    trap 'exit 143' TERM

    if [[ $subcommand == -h || $subcommand == --help ]]; then
        show_report_help
        return "$?"
    fi

    if [[ $subcommand != generate ]]; then
        cli_error "Expected subcommand: report generate"
        return "$EXIT_USAGE"
    fi

    shift

    while (( $# > 0 ))
    do
        case $1 in
            -o|--output)
                require_option_value "$@" || return "$?"
                output=$2
                shift 2
                ;;
            --force)
                force=1
                shift
                ;;
            -h|--help)
                show_report_help
                return "$?"
                ;;
            *)
                cli_error "Unknown report option: $1"
                return "$EXIT_USAGE"
                ;;
        esac
    done

    if [[ -z $output ]]; then
        cli_error "Report output destination is required"
        return "$EXIT_USAGE"
    fi

    directory=$(dirname -- "$output") ||
        return "$EXIT_INTERNAL"

    if [[ ! -d $directory || ! -w $directory ]]; then
        cli_error "Report directory unavailable"
        return "$EXIT_RESOURCE"
    fi

    if [[ -L $output ||
          ( -e $output && ! -f $output ) ]]; then

        cli_error "Unsafe report destination"
        return "$EXIT_RESOURCE"
    fi

    if [[ -e $output && $force == 0 ]]; then
        cli_error "Report already exists; use --force to replace"
        return "$EXIT_USAGE"
    fi

    app_log INFO "Collecting infrastructure report data" ||
        return "$?"

    system_data=$(collect_system_json) ||
        return "$?"

    disk_data=$(collect_disk_json / 80) ||
        return "$?"

    temporary=$(mktemp -- "$directory/.opsctl-report.XXXXXXXX") ||
        return "$EXIT_RESOURCE"

    if ! jq -n \
        --argjson system "$system_data" \
        --argjson disk "$disk_data" \
        '{
            schema_version: 1,
            system: $system,
            disk: $disk
        }' > "$temporary"; then

        cli_error "Report generation failed"
        return "$EXIT_INTERNAL"
    fi

    if ! jq -e '
        .schema_version == 1 and
        (.system | type == "object") and
        (.disk | type == "object")
    ' "$temporary" >/dev/null; then

        cli_error "Generated report failed validation"
        return "$EXIT_INTERNAL"
    fi

    if (( force == 1 )); then

        mv -fT -- "$temporary" "$output" ||
            return "$EXIT_INTERNAL"

        temporary=

    else

        # Publish without replacing an existing destination.

        ln -T -- "$temporary" "$output" ||
            return "$EXIT_INTERNAL"

        rm -- "$temporary" ||
            return "$EXIT_INTERNAL"

        temporary=

    fi

    app_log INFO "Report successfully published" ||
        return "$?"

    case $OUTPUT_FORMAT in
        json)
            jq -n \
                --arg output "$output" \
                '{status: "generated", output: $output}' ||
                return "$EXIT_INTERNAL"
            ;;
        text)
            printf 'Report generated: %s\n' "$output" ||
                return "$EXIT_INTERNAL"
            ;;
    esac

    return "$EXIT_SUCCESS"
)
