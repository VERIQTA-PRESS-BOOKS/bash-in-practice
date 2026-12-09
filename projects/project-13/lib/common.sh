#!/usr/bin/env bash

diagnostic() {
    printf 'auditctl: %s\n' "$*" >&2
}

fatal() {
    local status=$1

    shift

    diagnostic "$@"
    exit "$status"
}

utc_now() {
    date -u '+%Y-%m-%dT%H:%M:%SZ'
}

require_dependency() {
    command -v "$1" >/dev/null 2>&1 ||
        fatal 4 "Missing dependency: $1"
}

validate_jobs() {
    [[ ${1-} =~ ^([1-9]|1[0-6])$ ]]
}

valid_report() {
    jq -es '
        length == 1 and
        (
            .[0] |
            .schema_version == 1 and
            (.servers | type == "array") and
            (.summary | type == "object")
        )
    ' "$1" >/dev/null
}
