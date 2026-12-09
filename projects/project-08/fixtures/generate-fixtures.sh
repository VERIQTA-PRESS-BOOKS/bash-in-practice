#!/usr/bin/env bash

set -euo pipefail
umask 077

root=$(
    cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")" &&
    pwd -P
)

mkdir -p \
    "$root/normal" \
    "$root/incident" \
    "$root/invalid" \
    "$root/rotated" \
    "$root/boundary"

emit() {
    local timestamp=$1
    local level=$2
    local service=$3
    local event=$4
    local request_id=$5
    local status=$6
    local duration=$7
    local message=$8

    jq -cn \
        --arg timestamp "$timestamp" \
        --arg level "$level" \
        --arg service "$service" \
        --arg event "$event" \
        --arg request_id "$request_id" \
        --argjson status "$status" \
        --argjson duration "$duration" \
        --arg message "$message" \
        '{
            timestamp: $timestamp,
            level: $level,
            service: $service,
            event: $event,
            request_id: $request_id,
            status: $status,
            duration_ms: $duration,
            message: $message
        }'
}

timestamp_at() {
    local base=$1
    local offset=$2
    local epoch

    epoch=$(date -u -d "$base" +%s)

    date -u -d "@$((epoch + offset))" \
        '+%Y-%m-%dT%H:%M:%SZ'
}

generate_normal() {
    local i
    local request
    local timestamp
    local duration

    for ((i=1; i<=20; i++)); do
        printf -v request 'req-normal-%03d' "$i"

        timestamp=$(
            timestamp_at \
                '2026-01-15T10:00:00Z' \
                "$((i * 5))"
        )

        duration=$((100 + i * 10))

        emit "$timestamp" INFO api-gateway \
            request_completed "$request" \
            200 "$duration" \
            "Customer request completed"
    done
}

generate_incident() {
    local i
    local request
    local start
    local t1 t2 t3 t4

    for ((i=1; i<=10; i++)); do
        printf -v request 'req-incident-%03d' "$i"

        start=$((i * 10))

        t1=$(timestamp_at \
            '2026-01-15T10:05:00Z' "$start")

        t2=$(timestamp_at \
            '2026-01-15T10:05:00Z' "$((start + 1))")

        t3=$(timestamp_at \
            '2026-01-15T10:05:00Z' "$((start + 2))")

        t4=$(timestamp_at \
            '2026-01-15T10:05:00Z' "$((start + 3))")

        emit "$t1" INFO order-service \
            order_started "$request" \
            null null "Order processing started"

        if (( i <= 6 )); then
            emit "$t2" ERROR database \
                connection_timeout "$request" \
                null 1500 "Database connection timed out"

            emit "$t3" ERROR payment-service \
                payment_timeout "$request" \
                504 2000 "Payment dependency timed out"

            emit "$t4" ERROR api-gateway \
                request_completed "$request" \
                504 3000 "Customer request failed"
        else
            emit "$t2" INFO database \
                query_completed "$request" \
                null 50 "Database query completed"

            emit "$t3" INFO payment-service \
                payment_completed "$request" \
                200 100 "Payment completed"

            emit "$t4" INFO api-gateway \
                request_completed "$request" \
                200 250 "Customer request completed"
        fi
    done

    for ((i=1; i<=5; i++)); do
        t1=$(timestamp_at \
            '2026-01-15T10:06:00Z' "$i")

        emit "$t1" WARN authentication-service \
            authentication_failed "" \
            401 null "Authentication rejected"
    done
}

generate_normal > "$root/normal/application.jsonl"

generate_incident > "$root/incident/application.jsonl"

{
    printf '%s\n' 'not valid JSON'
    printf '%s\n' '{"level":"ERROR"}'
    printf '%s\n' '["unexpected","array"]'

    emit '2026-02-30T10:00:00Z' \
        INFO api-gateway request_completed \
        req-invalid-001 200 100 \
        "Invalid calendar date"

    emit '2026-01-15T10:00:00Z' \
        UNKNOWN api-gateway request_completed \
        req-invalid-002 200 100 \
        "Invalid severity"

    emit '2026-01-15T10:00:00Z' \
        INFO api-gateway request_completed \
        req-invalid-003 200 -50 \
        "Invalid duration"

} > "$root/invalid/application.jsonl"

gzip -c "$root/normal/application.jsonl" \
    > "$root/rotated/application.jsonl.gz"

{
    emit '2026-01-15T10:00:00Z' \
        INFO api-gateway request_completed \
        req-boundary-001 200 100 \
        'Message contains spaces and $HOME'

    emit '2026-01-15T10:00:01Z' \
        WARN order-service unusual_message \
        req-boundary-002 null null \
        'Literal $(touch unexpected-file)'

    emit '2026-01-15T10:00:02Z' \
        INFO api-gateway request_completed \
        req-boundary-003 200 200 \
        $'Message contains a tab\tand newline\n'

} > "$root/boundary/application.jsonl"

printf 'Synthetic log fixtures generated\n'
