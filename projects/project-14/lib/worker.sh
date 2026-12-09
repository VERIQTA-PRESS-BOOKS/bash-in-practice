#!/usr/bin/env bash

write_unavailable_result() {
    local endpoint=$1
    local state=$2
    local reason=$3
    local attempts=$4

    jq -n \
        --arg id "$(jq -r '.id' <<< "$endpoint")" \
        --arg state "$state" \
        --arg reason "$reason" \
        --argjson attempts "$attempts" \
        '{
            id: $id,
            state: $state,
            reason: $reason,
            complete: false,
            attempts: $attempts,
            curl_status: null,
            http_status: null,
            latency_ms: null,
            expected_health: null,
            observed_health: null
        }'
}

monitor_endpoint() (
    umask 077

    local endpoint=$1
    local defaults=$2
    local endpoint_dir=$3

    local max_attempts initial_delay maximum_delay
    local attempt attempt_dir
    local engine_status curl_status http_status
    local retry_after delay
    local retry_stop="not_retryable"
    local started_at finished_at
    local temporary_result

    mkdir -m 700 -- "$endpoint_dir" ||
        return "$EXIT_INTERNAL"

    max_attempts=$(
        jq -er '.max_attempts' <<< "$defaults"
    ) || return "$EXIT_INTERNAL"

    initial_delay=$(
        jq -er '.retry_delay_seconds' <<< "$defaults"
    ) || return "$EXIT_INTERNAL"

    maximum_delay=$(
        jq -er '.max_retry_delay_seconds' <<< "$defaults"
    ) || return "$EXIT_INTERNAL"

    started_at=$(utc_timestamp) ||
        return "$EXIT_INTERNAL"

    temporary_result="$endpoint_dir/result.tmp"

    : > "$endpoint_dir/attempts.jsonl" ||
        return "$EXIT_INTERNAL"

    for ((attempt=1;
          attempt<=max_attempts;
          attempt++))
    do

        printf -v attempt_dir \
            '%s/attempt-%02d' \
            "$endpoint_dir" \
            "$attempt"

        execute_request \
            "$endpoint" \
            "$defaults" \
            "$attempt_dir"

        engine_status=$?

        if (( engine_status == EXIT_UNKNOWN )); then

            write_unavailable_result \
                "$endpoint" \
                "UNKNOWN" \
                "credential_unavailable_or_invalid" \
                "$((attempt - 1))" \
                > "$temporary_result" ||
                return "$EXIT_INTERNAL"

            retry_stop="credential_unavailable"
            break

        elif (( engine_status != 0 )); then

            write_unavailable_result \
                "$endpoint" \
                "ERROR" \
                "request_engine_internal_failure" \
                "$attempt" \
                > "$temporary_result" ||
                return "$EXIT_INTERNAL"

            retry_stop="internal_failure"
            break
        fi

        curl_status=$(
            cat "$attempt_dir/curl-status"
        ) || return "$EXIT_INTERNAL"

        http_status=$(
            jq -er '.http_code' \
                "$attempt_dir/metadata.json"
        ) || return "$EXIT_INTERNAL"

        jq -cn \
            --argjson attempt "$attempt" \
            --argjson curl_status "$curl_status" \
            --argjson http_status "$http_status" \
            --argjson seconds "$(
                jq -er '.time_total' \
                    "$attempt_dir/metadata.json"
            )" \
            '{
                attempt: $attempt,
                curl_status: $curl_status,
                http_status: $http_status,
                elapsed_seconds: $seconds
            }' >> "$endpoint_dir/attempts.jsonl" ||
            return "$EXIT_INTERNAL"

        if ! is_retryable \
            "$curl_status" "$http_status"
        then
            retry_stop="not_retryable"
            break
        fi

        if (( attempt == max_attempts )); then
            retry_stop="attempt_limit_reached"
            break
        fi

        retry_after=""

        if (( http_status == 429 ||
              http_status == 503 ))
        then
            retry_after=$(
                extract_retry_after \
                    "$attempt_dir/headers"
            ) || retry_after=""
        fi

        if ! delay=$(
            calculate_retry_delay \
                "$attempt" \
                "$initial_delay" \
                "$maximum_delay" \
                "$retry_after"
        )
        then
            retry_stop="retry_after_exceeds_policy"
            break
        fi

        sleep "$delay" ||
            return "$EXIT_INTERNAL"

    done

    if [[ ! -f "$temporary_result" ]]; then

        assess_response \
            "$endpoint" \
            "$defaults" \
            "$attempt_dir" \
            "$attempt" \
            > "$temporary_result" ||
            return "$EXIT_INTERNAL"
    fi

    finished_at=$(utc_timestamp) ||
        return "$EXIT_INTERNAL"

    jq \
        --arg started_at "$started_at" \
        --arg finished_at "$finished_at" \
        --arg retry_stop "$retry_stop" \
        '. + {
            started_at: $started_at,
            finished_at: $finished_at,
            retry_stop: $retry_stop
        }' "$temporary_result" \
        > "$endpoint_dir/result.publish" ||
        return "$EXIT_INTERNAL"

    mv -- \
        "$endpoint_dir/result.publish" \
        "$endpoint_dir/result.json" ||
        return "$EXIT_INTERNAL"

    rm -f -- "$temporary_result" ||
        return "$EXIT_INTERNAL"

    return 0
)
