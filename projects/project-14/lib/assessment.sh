#!/usr/bin/env bash

assess_response() {
    local endpoint=$1
    local defaults=$2
    local evidence_dir=$3
    local attempts=$4

    local curl_status http_status
    local content_type elapsed_seconds
    local latency_ms expected_http
    local expected_health actual_health=""
    local warning_latency critical_latency

    local state="HEALTHY"
    local reason="all_checks_passed"
    local complete=true

    curl_status=$(
        cat "$evidence_dir/curl-status"
    ) || return "$EXIT_INTERNAL"

    http_status=$(
        jq -er '.http_code' \
            "$evidence_dir/metadata.json"
    ) || return "$EXIT_INTERNAL"

    content_type=$(
        jq -r '.content_type // ""' \
            "$evidence_dir/metadata.json"
    ) || return "$EXIT_INTERNAL"

    elapsed_seconds=$(
        jq -er '.time_total' \
            "$evidence_dir/metadata.json"
    ) || return "$EXIT_INTERNAL"

    latency_ms=$(
        seconds_to_milliseconds "$elapsed_seconds"
    ) || return "$EXIT_INTERNAL"

    expected_http=$(
        jq -er '.expected_http_status' \
            <<< "$endpoint"
    ) || return "$EXIT_INTERNAL"

    expected_health=$(
        jq -er '.expected_health' \
            <<< "$endpoint"
    ) || return "$EXIT_INTERNAL"

    warning_latency=$(
        jq -er '.warning_latency_ms' \
            <<< "$defaults"
    ) || return "$EXIT_INTERNAL"

    critical_latency=$(
        jq -er '.critical_latency_ms' \
            <<< "$defaults"
    ) || return "$EXIT_INTERNAL"

    if (( curl_status != 0 )); then

        case "$curl_status" in

            6)
                state="UNKNOWN"
                reason="dns_resolution_failed"
                complete=false
                ;;

            7)
                state="UNKNOWN"
                reason="connection_failed"
                complete=false
                ;;

            28)
                state="UNKNOWN"
                reason="request_timeout"
                complete=false
                ;;

            35|60)
                state="UNKNOWN"
                reason="tls_verification_or_connection_failed"
                complete=false
                ;;

            63)
                state="UNHEALTHY"
                reason="response_size_limit_exceeded"
                ;;

            3|23|26|27)
                state="ERROR"
                reason="request_engine_failure"
                complete=false
                ;;

            *)
                state="UNKNOWN"
                reason="transfer_failed"
                complete=false
                ;;
        esac

    elif (( http_status == 401 ||
            http_status == 403 ))
    then

        state="UNKNOWN"
        reason="authentication_or_authorization_failed"
        complete=false

    elif (( http_status == 429 )); then

        state="UNKNOWN"
        reason="rate_limit_exceeded"
        complete=false

    elif (( http_status != expected_http )); then

        state="UNHEALTHY"
        reason="unexpected_http_status"

    elif [[ ! "${content_type,,}" =~ \
        ^application/json([[:space:]]*;.*)?$ ]]
    then

        state="UNHEALTHY"
        reason="unexpected_content_type"

    elif ! jq -e -s '
        length == 1
        and (
            .[0]
            | type == "object"
            and (.status | type == "string")
        )
    ' "$evidence_dir/body" >/dev/null 2>&1
    then

        state="UNHEALTHY"
        reason="invalid_json_or_health_schema"

    else

        actual_health=$(
            jq -r '.status' \
                "$evidence_dir/body"
        ) || return "$EXIT_INTERNAL"

        if [[ "$actual_health" != "$expected_health" ]]
        then

            state="UNHEALTHY"
            reason="application_health_failed"

        elif (( latency_ms >= critical_latency )); then

            state="UNHEALTHY"
            reason="critical_latency_exceeded"

        elif (( latency_ms >= warning_latency )); then

            state="DEGRADED"
            reason="warning_latency_exceeded"

        elif (( attempts > 1 )); then

            state="DEGRADED"
            reason="recovered_after_retry"

        fi
    fi

    jq -n \
        --arg id "$(jq -r '.id' <<< "$endpoint")" \
        --arg state "$state" \
        --arg reason "$reason" \
        --arg actual_health "$actual_health" \
        --arg expected_health "$expected_health" \
        --argjson complete "$complete" \
        --argjson attempts "$attempts" \
        --argjson curl_status "$curl_status" \
        --argjson http_status "$http_status" \
        --argjson latency_ms "$latency_ms" \
        '{
            id: $id,
            state: $state,
            reason: $reason,
            complete: $complete,
            attempts: $attempts,
            curl_status: $curl_status,
            http_status: (
                if $http_status == 0
                then null
                else $http_status
                end
            ),
            latency_ms: $latency_ms,
            expected_health: $expected_health,
            observed_health: (
                if $actual_health == ""
                then null
                else $actual_health
                end
            )
        }'
}
