#!/usr/bin/env bash

declare -a ACTIVE_PIDS=()
declare -a ACTIVE_ENDPOINTS=()

validate_worker_result() {
    local result_file=$1
    local endpoint_id=$2

    [[ -f "$result_file" ]] || return 1

    jq -e -s \
        --arg id "$endpoint_id" '

        length == 1
        and (
            .[0]
            | type == "object"
            and .id == $id
            and (
                .state as $state
                | [
                    "HEALTHY",
                    "DEGRADED",
                    "UNHEALTHY",
                    "UNKNOWN",
                    "ERROR"
                ]
                | index($state) != null
            )
            and (.complete | type == "boolean")
            and (.reason | type == "string")
            and (.attempts | type == "number")
        )

    ' "$result_file" >/dev/null 2>&1
}

publish_worker_failure() {
    local endpoint=$1
    local endpoint_dir=$2
    local reason=$3

    mkdir -p -- "$endpoint_dir" ||
        return "$EXIT_INTERNAL"

    write_unavailable_result \
        "$endpoint" \
        "ERROR" \
        "$reason" \
        0 \
        > "$endpoint_dir/controller-error.tmp" ||
        return "$EXIT_INTERNAL"

    mv -- \
        "$endpoint_dir/controller-error.tmp" \
        "$endpoint_dir/result.json" ||
        return "$EXIT_INTERNAL"
}

wait_for_batch() {
    local run_dir=$1

    local index pid endpoint endpoint_id
    local worker_status result_file

    for index in "${!ACTIVE_PIDS[@]}"
    do
        pid=${ACTIVE_PIDS[$index]}
        endpoint=${ACTIVE_ENDPOINTS[$index]}

        endpoint_id=$(
            jq -er '.id' <<< "$endpoint"
        ) || return "$EXIT_INTERNAL"

        wait "$pid"
        worker_status=$?

        result_file="$run_dir/endpoints/$endpoint_id/result.json"

        if (( worker_status != 0 )); then

            publish_worker_failure \
                "$endpoint" \
                "$run_dir/endpoints/$endpoint_id" \
                "worker_execution_failed" ||
                return "$EXIT_INTERNAL"

        elif ! validate_worker_result \
            "$result_file" "$endpoint_id"
        then

            publish_worker_failure \
                "$endpoint" \
                "$run_dir/endpoints/$endpoint_id" \
                "worker_result_missing_or_invalid" ||
                return "$EXIT_INTERNAL"
        fi

        unset 'ACTIVE_PIDS[index]'
        unset 'ACTIVE_ENDPOINTS[index]'

    done

    ACTIVE_PIDS=()
    ACTIVE_ENDPOINTS=()

    return 0
}

stop_active_workers() {
    local pid

    for pid in "${ACTIVE_PIDS[@]}"
    do
        kill -TERM "$pid" 2>/dev/null || :
    done

    for pid in "${ACTIVE_PIDS[@]}"
    do
        wait "$pid" 2>/dev/null || :
    done

    ACTIVE_PIDS=()
    ACTIVE_ENDPOINTS=()
}

record_interruption() {
    local run_dir=$1
    local signal=$2
    local status=$3

    trap '' INT TERM

    stop_active_workers

    jq -n \
        --arg signal "$signal" \
        --arg interrupted_at "$(utc_timestamp)" \
        --argjson exit_status "$status" \
        '{
            complete: false,
            state: "INTERRUPTED",
            signal: $signal,
            interrupted_at: $interrupted_at,
            exit_status: $exit_status
        }' > "$run_dir/interrupted.json"

    exit "$status"
}

run_monitoring() {
    local config_file=$1
    local jobs=$2
    local run_dir=$3

    local defaults endpoint endpoint_id
    local endpoint_file

    local -a endpoints=()

    mkdir -m 700 -- "$run_dir/endpoints" ||
        return "$EXIT_INTERNAL"

    defaults=$(
        jq -ce '.defaults' "$config_file"
    ) || return "$EXIT_INTERNAL"

    endpoint_file="$run_dir/endpoint-definitions.jsonl"

    jq -c '.endpoints[]' "$config_file" \
        > "$endpoint_file" ||
        return "$EXIT_INTERNAL"

    mapfile -t endpoints < "$endpoint_file" ||
        return "$EXIT_INTERNAL"

    ACTIVE_PIDS=()
    ACTIVE_ENDPOINTS=()

    trap 'record_interruption "$run_dir" INT 130' INT
    trap 'record_interruption "$run_dir" TERM 143' TERM

    for endpoint in "${endpoints[@]}"
    do
        endpoint_id=$(
            jq -er '.id' <<< "$endpoint"
        ) || {
            stop_active_workers
            return "$EXIT_INTERNAL"
        }

        monitor_endpoint \
            "$endpoint" \
            "$defaults" \
            "$run_dir/endpoints/$endpoint_id" &

        ACTIVE_PIDS+=("$!")
        ACTIVE_ENDPOINTS+=("$endpoint")

        if (( ${#ACTIVE_PIDS[@]} >= jobs )); then

            wait_for_batch "$run_dir" || {
                stop_active_workers
                return "$EXIT_INTERNAL"
            }
        fi
    done

    if (( ${#ACTIVE_PIDS[@]} > 0 )); then

        wait_for_batch "$run_dir" || {
            stop_active_workers
            return "$EXIT_INTERNAL"
        }
    fi

    trap - INT TERM

    return 0
}
