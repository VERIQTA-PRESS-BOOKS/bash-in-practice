#!/usr/bin/env bash
set -euo pipefail

if http_status=$(curl --disable --silent --show-error --output /dev/null \
    --connect-timeout 2 --max-time 5 --write-out '%{http_code}' \
    http://127.0.0.1:8080/unavailable); then
    printf 'curl status: 0, HTTP status: %s\n' "$http_status"
else
    status=$?
    printf 'curl status: %s, HTTP status: %s\n' "$status" "$http_status"
fi
