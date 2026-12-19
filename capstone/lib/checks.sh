#!/usr/bin/env bash

get_hostname_value() {
    hostname
}

get_os_name() {
    if [[ ! -r /etc/os-release ]]; then
        printf 'unknown\n'
        return 1
    fi

    local pretty_name=""

    while IFS='=' read -r key value; do
        if [[ "$key" == "PRETTY_NAME" ]]; then
            pretty_name="${value%\"}"
            pretty_name="${pretty_name#\"}"

            printf '%s\n' "$pretty_name"
            return 0
        fi
    done < /etc/os-release

    printf 'unknown\n'
    return 1
}

get_disk_usage() {
    local mount_point="${1:-/}"
    local usage

    usage="$(
        LC_ALL=C df -P -- "$mount_point" |
        awk 'NR==2 {gsub(/%/, "", $5); print $5}'
    )" || return 1

    [[ "$usage" =~ ^[0-9]+$ ]] || return 1

    printf '%s\n' "$usage"
}

check_disk_usage() {
    local mount_point="$1"
    local threshold="$2"
    local usage="${3:-}"

    [[ -n "$usage" ]] || usage="$(get_disk_usage "$mount_point")" || {
        log_error \
            "Could not determine disk usage for $mount_point"
        return 1
    }

    log_debug \
        "Disk usage for $mount_point: ${usage}%"

    if (( 10#$usage >= 10#$threshold )); then
        log_warn \
            "Disk usage is ${usage}% on $mount_point; threshold is ${threshold}%"
        return 1
    fi

    log_info \
        "Disk usage OK: ${usage}% on $mount_point"

    return 0
}

get_memory_usage() {
    awk '
        $1 == "MemTotal:" { total = $2 }
        $1 == "MemAvailable:" { available = $2 }
        END {
            if (total !~ /^[0-9]+$/ || available !~ /^[0-9]+$/ ||
                total <= 0 || available > total) exit 1
            printf "%d\n", (total - available) * 100 / total
        }
    ' /proc/meminfo
}

check_memory_usage() {
    local threshold="$1"
    local usage="${2:-}"

    [[ -n "$usage" ]] || usage="$(get_memory_usage)" || {
        log_error "Could not calculate memory usage"
        return 1
    }

    log_debug "Memory usage: ${usage}%"

    if (( 10#$usage >= 10#$threshold )); then
        log_warn \
            "Memory usage is ${usage}%; threshold is ${threshold}%"
        return 1
    fi

    log_info "Memory usage OK: ${usage}%"

    return 0
}

check_process() {
    local process_name="$1"

    if pgrep -x -- "$process_name" >/dev/null 2>&1; then
        log_info "Process running: $process_name"
        return 0
    fi

    log_warn "Process not running: $process_name"
    return 1
}

check_service() {
    local service_name="$1"

    if systemctl is-active --quiet -- "$service_name"; then
        log_info "Service active: $service_name"
        return 0
    fi

    log_warn "Service inactive: $service_name"
    return 1
}

restart_service() {
    local service_name="$1"

    log_warn \
        "Restart requested for service: $service_name"

    run_mutation systemctl restart -- "$service_name"
}

check_port() {
    local port="$1"

    if ss -ltn |
        awk 'NR > 1 {print $4}' |
        grep -Eq "(^|:)$port$"
    then
        log_info "TCP port listening: $port"
        return 0
    fi

    log_warn "TCP port not listening: $port"
    return 1
}

check_endpoint_once() {
    local endpoint="$1"
    local status

    status="$(curl --disable --globoff --fail --silent \
        --connect-timeout 5 --max-time 10 --proto '=http,https' \
        --output /dev/null --write-out '%{http_code}' \
        --url "$endpoint" 2>/dev/null)" ||
        return 1
    [[ "$status" == 2[0-9][0-9] ]]
}

check_endpoint() {
    local endpoint="$1"

    if retry_with_backoff \
        3 \
        check_endpoint_once \
        "$endpoint"
    then
        log_info "Endpoint check passed"
        return 0
    fi

    log_warn "Endpoint check failed"
    return 1
}

call_status_api() {
    local api_url="$1"
    local response

    if ! response="$(
        curl --disable --globoff \
            -fs \
            --connect-timeout 5 \
            --max-time 10 \
            --proto "=http,https" --url "$api_url" 2>/dev/null
    )"
    then
        log_warn "API request failed"
        return 1
    fi

    if ! jq -es 'length == 1 and (.[0] | type == "object")' >/dev/null 2>&1 <<< "$response"; then
        log_warn "API returned invalid JSON"
        return 1
    fi

    printf '%s\n' "$response"
}

check_api_status() {
    local api_url="$1"
    local response
    local status

    response="$(call_status_api "$api_url")" ||
        return 1

    status="$(
        jq -r '.status // empty' <<< "$response"
    )"

    if [[ "$status" == "healthy" ]]; then
        log_info "API reports healthy status"
        return 0
    fi

    log_warn \
        "API did not report healthy status"

    return 1
}

get_log_matches() {
    local log_file="$1"
    local pattern="$2"
    local max_lines="${3:-20}"
    local -a statuses

    [[ -r "$log_file" ]] || return 2

    grep -E -- "$pattern" "$log_file" |
        tail -n "$max_lines"
    statuses=("${PIPESTATUS[@]}")

    (( statuses[1] == 0 && statuses[0] <= 1 ))
}

check_remote_host() {
    local remote_host="$1"

    timeout --kill-after=2s 15s ssh -n \
        -o BatchMode=yes -o StrictHostKeyChecking=yes \
        -o ConnectTimeout=5 \
        -- "$remote_host" \
        hostname >/dev/null
}

check_remote_host_with_retry() {
    local remote_host="$1"

    if retry_with_backoff \
        3 \
        check_remote_host \
        "$remote_host"
    then
        log_info \
            "Remote host reachable: $remote_host"
        return 0
    fi

    log_warn \
        "Remote host check failed: $remote_host"

    return 1
}
