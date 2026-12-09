#!/usr/bin/env bash

set -u

if (( $# != 4 )); then
    printf 'Usage: %s NAME DELAY STATUS MESSAGE\n' \
        "$0" >&2

    exit 2
fi

name=$1
delay=$2
status=$3
message=$4

[[ $delay =~ ^[0-9]{1,3}$ ]] ||
    exit 2

[[ $status =~ ^[0-9]{1,3}$ ]] ||
    exit 2

delay=$((10#$delay))
status=$((10#$status))

(( delay <= 120 && status <= 255 )) ||
    exit 2

printf 'START task=%s pid=%s\n' \
    "$name" "$$"

trap '
    printf "TERMINATED task=%s\n" "$name" >&2
    exit 143
' TERM

sleep "$delay" || exit "$?"

printf 'MESSAGE: %s\n' "$message"

if (( status != 0 )); then
    printf 'ERROR task=%s status=%s\n' \
        "$name" "$status" >&2
else
    printf 'SUCCESS task=%s\n' "$name"
fi

exit "$status"
