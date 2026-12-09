#!/usr/bin/env bash

collect_live() {
    local host=$1
    local port=$2
    local user=$3
    local output=$4
    local errors=$5

    local -a options=(
        -F /dev/null
        -T
        -p "$port"
        -i "$IDENTITY_FILE"
        -o IdentitiesOnly=yes
        -o BatchMode=yes
        -o StrictHostKeyChecking=yes
        -o "UserKnownHostsFile=$KNOWN_HOSTS"
        -o GlobalKnownHostsFile=/dev/null
        -o UpdateHostKeys=no
        -o ConnectTimeout=5
        -o ConnectionAttempts=1
        -o ServerAliveInterval=5
        -o ServerAliveCountMax=2
        -o ForwardAgent=no
        -o ClearAllForwardings=yes
        -o RequestTTY=no
    )

    (
        ulimit -f 4096 || exit 125

        timeout \
            --signal=TERM \
            --kill-after=3s \
            60s \
            ssh "${options[@]}" \
            -- "$user@$host" \
            'bash -s' \
            < "$COLLECTOR"
    ) > "$output" 2> "$errors"
}

collect_fixture() {
    local id=$1
    local output=$2
    local errors=$3

    local directory="$FIXTURE_ROOT/$id"
    local status

    if [[ ! -f $directory/status ]]; then
        printf 'Fixture unavailable for %s\n' \
            "$id" > "$errors"

        return 125
    fi

    status=$(<"$directory/status")

    case $status in
        0|10|11|12|124|125|126|127|137|255)
            ;;
        *)
            printf 'Invalid fixture status\n' > "$errors"
            return 125
            ;;
    esac

    if [[ -f $directory/stderr.txt ]]; then
        cp -- "$directory/stderr.txt" "$errors" ||
            return 125
    else
        : > "$errors" || return 125
    fi

    if [[ -f $directory/response.json ]]; then
        cp -- "$directory/response.json" "$output" ||
            return 125
    else
        : > "$output" || return 125
    fi

    return "$status"
}

classify_transport() {
    case $1 in
        0)
            printf 'COLLECTED\n'
            ;;
        124)
            printf 'TIMEOUT\n'
            ;;
        255)
            printf 'SSH_FAILED\n'
            ;;
        125|126|127|137|153)
            printf 'INTERNAL_ERROR\n'
            ;;
        *)
            printf 'REMOTE_FAILED\n'
            ;;
    esac
}
