#!/usr/bin/env bash

prepare_authentication() {
    local auth_env=$1
    local header_file=$2
    local token

    if [[ "$auth_env" == "null" ]]; then
        return 0
    fi

    if [[ ! -v "$auth_env" ]]; then
        return "$EXIT_UNKNOWN"
    fi

    token=${!auth_env}

    if [[ -z "$token" ||
          ${#token} -gt 4096 ||
          ! "$token" =~ ^[A-Za-z0-9._~+/=-]+$ ]]
    then
        return "$EXIT_UNKNOWN"
    fi

    (
        umask 077

        printf 'Authorization: Bearer %s\n' \
            "$token" > "$header_file"
    ) || return "$EXIT_INTERNAL"

    return 0
}

execute_request() (
    umask 077

    local endpoint=$1
    local defaults=$2
    local evidence_dir=$3

    local url auth_env
    local connect_timeout request_timeout
    local max_body_bytes
    local header_file=""
    local auth_status curl_status
    local file_size

    local -a curl_arguments

    url=$(jq -er '.url' <<< "$endpoint") ||
        return "$EXIT_INTERNAL"

    auth_env=$(jq -r '.auth_env' <<< "$endpoint") ||
        return "$EXIT_INTERNAL"

    connect_timeout=$(
        jq -er '.connect_timeout_seconds' \
            <<< "$defaults"
    ) || return "$EXIT_INTERNAL"

    request_timeout=$(
        jq -er '.request_timeout_seconds' \
            <<< "$defaults"
    ) || return "$EXIT_INTERNAL"

    max_body_bytes=$(
        jq -er '.max_body_bytes' \
            <<< "$defaults"
    ) || return "$EXIT_INTERNAL"

    mkdir -m 700 -- "$evidence_dir" ||
        return "$EXIT_INTERNAL"

    trap '
        if [[ -n "$header_file" ]]; then
            rm -f -- "$header_file"
        fi
    ' EXIT

    trap 'exit 130' INT
    trap 'exit 143' TERM

    curl_arguments=(
        --disable
        --silent
        --show-error
        --request GET
        --globoff
        --proto '=http,https'
        --noproxy '*'
        --connect-timeout "$connect_timeout"
        --max-time "$request_timeout"
        --max-filesize "$max_body_bytes"
        --header 'Accept: application/json'
        --output "$evidence_dir/body"
        --dump-header "$evidence_dir/headers"
        --write-out '%{json}\n'
    )

    if [[ "$auth_env" != "null" ]]; then

        header_file=$(mktemp) ||
            return "$EXIT_INTERNAL"

        prepare_authentication \
            "$auth_env" \
            "$header_file"

        auth_status=$?

        if (( auth_status != 0 )); then
            return "$auth_status"
        fi

        curl_arguments+=(
            --header "@$header_file"
        )
    fi

    curl "${curl_arguments[@]}" \
        --url "$url" \
        > "$evidence_dir/metadata.json" \
        2> "$evidence_dir/stderr.log"

    curl_status=$?

    printf '%s\n' "$curl_status" \
        > "$evidence_dir/curl-status" ||
        return "$EXIT_INTERNAL"

    if [[ -f "$evidence_dir/body" ]]; then

        file_size=$(
            wc -c < "$evidence_dir/body"
        ) || return "$EXIT_INTERNAL"

        if (( file_size > max_body_bytes )); then

            rm -f -- "$evidence_dir/body" ||
                return "$EXIT_INTERNAL"

            printf '63\n' \
                > "$evidence_dir/curl-status" ||
                return "$EXIT_INTERNAL"
        fi
    fi

    if ! jq -e '
        type == "object"
        and (.http_code | type == "number")
        and (.time_total | type == "number")
    ' "$evidence_dir/metadata.json" \
        >/dev/null 2>&1
    then
        return "$EXIT_INTERNAL"
    fi

    return 0
)

is_retryable() {
    local curl_status=$1
    local http_status=$2

    case "$curl_status" in
        6|7|18|28|52|55|56)
            return 0
            ;;
        0)
            ;;
        *)
            return 1
            ;;
    esac

    case "$http_status" in
        408|429|500|502|503|504)
            return 0
            ;;
        *)
            return 1
            ;;
    esac
}

extract_retry_after() {
    local headers_file=$1

    [[ -f "$headers_file" ]] || return 1

    awk '
        {
            sub(/\r$/, "")
        }

        /^HTTP\// {
            value = ""
        }

        tolower($0) ~ /^retry-after:/ {
            sub(/^[^:]*:[[:space:]]*/, "")
            value = $0
        }

        END {
            if (value != "")
                print value
        }
    ' "$headers_file"
}

calculate_retry_delay() {
    local attempt=$1
    local initial_delay=$2
    local maximum_delay=$3
    local retry_after=${4:-}

    local delay

    delay=$((initial_delay * 2 ** (attempt - 1)))

    if (( delay > maximum_delay )); then
        delay=$maximum_delay
    fi

    if [[ -n "$retry_after" ]]; then

        if [[ ! "$retry_after" =~ ^[0-9]{1,9}$ ]]
        then
            return 1
        fi

        retry_after=$((10#$retry_after))

        if (( retry_after > maximum_delay )); then
            return 1
        fi

        if (( retry_after > delay )); then
            delay=$retry_after
        fi
    fi

    printf '%s\n' "$delay"
}
