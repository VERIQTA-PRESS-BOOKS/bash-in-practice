#!/usr/bin/env bash

process_identity() {

    local pid=$1
    local record
    local remainder
    local -a fields

    [[ $pid =~ ^[1-9][0-9]*$ ]] || return 1

    [[ -r "/proc/$pid/stat" ]] || return 1

    IFS= read -r record < "/proc/$pid/stat" ||
        return 1

    remainder=${record##*) }

    read -r -a fields <<< "$remainder"

    (( ${#fields[@]} >= 20 )) || return 1

    [[ ${fields[0]} != Z ]] || return 1

    printf '%s\n' "${fields[19]}"
}

managed_process_alive() {

    local pid
    local expected
    local actual

    [[ -f "$STATE/process.json" ]] || return 1

    pid=$(jq -er '.pid' "$STATE/process.json") ||
        return 1

    expected=$(
        jq -er '.start_time' "$STATE/process.json"
    ) || return 1

    actual=$(process_identity "$pid") || return 1

    [[ $actual == "$expected" ]]
}

activate_release() {

    local version=$1
    local temporary

    valid_version "$version" || return 1

    [[ -d "$RELEASES/$version" ]] || return 1
    [[ ! -L "$RELEASES/$version" ]] || return 1

    if [[ -e "$RUNTIME/current" &&
          ! -L "$RUNTIME/current" ]]; then
        error "Current release pointer is not a symlink"
        return 1
    fi

    temporary=$(
        mktemp -d "$RUNTIME/.pointer.XXXXXXXX"
    ) || return 1

    if ! ln -s \
        "releases/$version" \
        "$temporary/current"
    then
        rmdir -- "$temporary"
        return 1
    fi

    if ! mv -fT \
        "$temporary/current" \
        "$RUNTIME/current"
    then
        rm -f -- "$temporary/current"
        rmdir -- "$temporary"
        return 1
    fi

    rmdir -- "$temporary"
}

start_service() {

    local version=$1
    local directory="$RELEASES/$version"
    local pid
    local identity
    local process_record

    if managed_process_alive; then
        error "Managed application already running"
        return 1
    fi

    [[ -f "$directory/server.py" ]] || return 1
    [[ -f "$directory/app.json" ]] || return 1

    nohup python3 -u \
        "$directory/server.py" \
        --port "$PORT" \
        --config "$directory/app.json" \
        >> "$LOGS/application-$version.log" \
        2>&1 \
        < /dev/null \
        9>&- &

    pid=$!

    identity=$(process_identity "$pid") || return 1

    process_record=$(
        jq -cn \
            --argjson pid "$pid" \
            --arg identity "$identity" \
            --arg version "$version" \
            '{
                pid: $pid,
                start_time: $identity,
                version: $version
            }'
    ) || return 1

    if ! write_atomic \
        "$STATE/process.json" \
        "$process_record"
    then
        if [[ $(process_identity "$pid") == "$identity" ]]; then
            kill -TERM "$pid" 2>/dev/null || true
        fi

        return 1
    fi

    event SERVICE_STARTED \
        "Started release $version with PID $pid"
}

stop_service() {

    local pid
    local attempt

    if ! managed_process_alive; then
        rm -f -- "$STATE/process.json"
        return 0
    fi

    pid=$(jq -er '.pid' "$STATE/process.json") ||
        return 1

    kill -TERM "$pid" 2>/dev/null || return 1

    for ((attempt=0; attempt<SHUTDOWN_TIMEOUT; attempt++)); do

        if ! managed_process_alive; then
            rm -f -- "$STATE/process.json"
            return 0
        fi

        sleep 1
    done

    if managed_process_alive; then
        error "Application did not stop within timeout"
        return 1
    fi

    rm -f -- "$STATE/process.json"
}
