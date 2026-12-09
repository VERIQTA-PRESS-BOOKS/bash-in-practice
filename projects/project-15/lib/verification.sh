#!/usr/bin/env bash

http_json() {

    local endpoint=$1
    local body_file=$2
    local status

    status=$(
        curl \
            --disable \
            --silent \
            --show-error \
            --noproxy '*' \
            --proto '=http' \
            --connect-timeout "$CONNECT_TIMEOUT" \
            --max-time "$REQUEST_TIMEOUT" \
            --max-filesize 65536 \
            --output "$body_file" \
            --write-out '%{http_code}' \
            "http://127.0.0.1:$PORT$endpoint"
    ) || return 1

    [[ $status == 200 ]] || return 1

    jq -es \
        'length == 1 and (.[0] | type == "object")' \
        "$body_file" >/dev/null
}

verify_round() {

    local expected=$1
    local body_file=$2
    local recorded_version

    managed_process_alive || return 1

    recorded_version=$(
        jq -er '.version' "$STATE/process.json"
    ) || return 1

    [[ $recorded_version == "$expected" ]] ||
        return 1

    http_json /healthz "$body_file" || return 1

    jq -e '.status == "alive"' \
        "$body_file" >/dev/null || return 1

    http_json /readyz "$body_file" || return 1

    jq -e \
        --arg version "$expected" '
        .status == "ready"
        and .version == $version
    ' "$body_file" >/dev/null || return 1

    http_json /api/version "$body_file" || return 1

    jq -e \
        --arg version "$expected" '
        .version == $version
        and .message == "northstar-service"
    ' "$body_file" >/dev/null || return 1

    managed_process_alive
}

verify_release() {

    local version=$1
    local attempt
    local consecutive=0
    local body_file

    body_file=$(
        mktemp "$RUN_DIR/.response.XXXXXXXX"
    ) || return 1

    for ((attempt=1; attempt<=ATTEMPTS; attempt++)); do

        if verify_round "$version" "$body_file"; then

            ((consecutive += 1))

            event VERIFY_PASS \
                "Release $version: attempt $attempt, consecutive $consecutive" ||
                {
                    rm -f -- "$body_file"
                    return 1
                }

            if (( consecutive >= REQUIRED_SUCCESSES )); then
                rm -f -- "$body_file"
                return 0
            fi

        else

            consecutive=0

            event VERIFY_FAIL \
                "Release $version: attempt $attempt failed" ||
                {
                    rm -f -- "$body_file"
                    return 1
                }
        fi

        if (( attempt < ATTEMPTS )); then
            sleep "$INTERVAL"
        fi
    done

    rm -f -- "$body_file"

    return 1
}
