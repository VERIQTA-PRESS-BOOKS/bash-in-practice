# Bash in Practice
# Project 06 — Configuration validation module

command_config() {
    local subcommand=${1-}
    local file=
    local line
    local key
    local value
    local required
    local line_number=0
    local errors=0
    local state

    local -A seen=()

    if [[ $subcommand == -h || $subcommand == --help ]]; then
        show_config_help
        return "$?"
    fi

    if [[ $subcommand != validate ]]; then
        cli_error "Expected subcommand: config validate"
        return "$EXIT_USAGE"
    fi

    shift

    while (( $# > 0 ))
    do
        case $1 in
            -i|--file)
                require_option_value "$@" || return "$?"
                file=$2
                shift 2
                ;;
            -h|--help)
                show_config_help
                return "$?"
                ;;
            *)
                cli_error "Unknown configuration option: $1"
                return "$EXIT_USAGE"
                ;;
        esac
    done

    if [[ -z $file ]]; then
        cli_error "Configuration file is required"
        return "$EXIT_USAGE"
    fi

    if ! validate_readable_file "$file"; then
        cli_error "Configuration file unavailable: $file"
        return "$EXIT_RESOURCE"
    fi

    app_log DEBUG "Validating configuration file" ||
        return "$?"

    while IFS= read -r line || [[ -n $line ]]
    do
        line_number=$((line_number + 1))

        # Permit Windows-style CRLF line endings.

        line=${line%$'\r'}

        # Ignore empty lines and full-line comments.

        if [[ $line =~ ^[[:space:]]*$ ||
              $line =~ ^[[:space:]]*# ]]; then
            continue
        fi

        # Require a restricted KEY=VALUE structure.

        if [[ ! $line =~ ^[A-Z_][A-Z0-9_]*= ]]; then
            cli_error "Line $line_number: invalid syntax"
            errors=$((errors + 1))
            continue
        fi

        key=${line%%=*}
        value=${line#*=}

        if [[ ${seen[$key]+present} ]]; then
            cli_error "Line $line_number: duplicate key $key"
            errors=$((errors + 1))
            continue
        fi

        seen["$key"]=1

        case $key in
            APP_NAME)
                if [[ ! $value =~ ^[a-zA-Z0-9][a-zA-Z0-9._-]*$ ]]; then
                    cli_error "Line $line_number: invalid APP_NAME"
                    errors=$((errors + 1))
                fi
                ;;
            ENVIRONMENT)
                case $value in
                    development|staging|production)
                        ;;
                    *)
                        cli_error "Line $line_number: invalid ENVIRONMENT"
                        errors=$((errors + 1))
                        ;;
                esac
                ;;
            PORT)
                if [[ ! $value =~ ^[1-9][0-9]{0,4}$ ]] ||
                   (( value > 65535 )); then

                    cli_error "Line $line_number: invalid PORT"
                    errors=$((errors + 1))
                fi
                ;;
            LOG_LEVEL)
                case $value in
                    DEBUG|INFO|WARN|ERROR)
                        ;;
                    *)
                        cli_error "Line $line_number: invalid LOG_LEVEL"
                        errors=$((errors + 1))
                        ;;
                esac
                ;;
            *)
                cli_error "Line $line_number: unknown key $key"
                errors=$((errors + 1))
                ;;
        esac

    done < "$file" || return "$EXIT_RESOURCE"

    # Verify required keys.

    for required in APP_NAME ENVIRONMENT PORT LOG_LEVEL
    do
        if [[ ! ${seen[$required]+present} ]]; then
            cli_error "Missing required key: $required"
            errors=$((errors + 1))
        fi
    done

    if (( errors == 0 )); then
        state=valid
    else
        state=invalid
    fi

    case $OUTPUT_FORMAT in
        json)
            require_command jq || return "$?"

            jq -n \
                --arg file "$file" \
                --arg status "$state" \
                --argjson errors "$errors" \
                '{
                    file: $file,
                    status: $status,
                    errors: $errors
                }' || return "$EXIT_INTERNAL"
            ;;
        text)
            printf 'Configuration: %s\nStatus: %s\nErrors: %s\n' \
                "$file" "$state" "$errors" ||
                return "$EXIT_INTERNAL"
            ;;
    esac

    if (( errors > 0 )); then
        return "$EXIT_UNHEALTHY"
    fi

    return "$EXIT_SUCCESS"
}
