#!/usr/bin/env bash

PROJECT=$(
    cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")/.." &&
    pwd -P
) || exit 1

REPORT=$(mktemp) || exit 1

trap 'rm -f -- "$REPORT"' EXIT

"$PROJECT/bin/healthctl" assess \
    --format json \
    "$@" > "$REPORT"

status=$?

if (( status <= 3 )); then
    jq -e '
        .schema_version == 1 and
        (.results | type == "array")
    ' "$REPORT" >/dev/null || {
        printf 'Invalid assessment report\n' >&2
        exit 5
    }
fi

case $status in
    0)
        printf 'Assessment accepted\n'
        ;;

    1)
        printf 'Warning conditions require review\n'
        ;;

    2)
        printf 'Critical conditions require investigation\n'
        ;;

    3)
        printf 'Assessment unavailable or incomplete\n'
        ;;

    4)
        printf 'Assessment configuration rejected\n' >&2
        ;;

    5)
        printf 'Assessment execution failed\n' >&2
        ;;

    *)
        printf 'Unexpected assessment status: %s\n' \
            "$status" >&2
        ;;
esac

if (( status <= 3 )); then
    jq -r '
        .results[] |
        select(
            .state == "CRITICAL" or
            .state == "UNKNOWN"
        ) |
        [.state, .id, .target, .message] |
        @tsv
    ' "$REPORT" || exit 5
fi

exit "$status"
