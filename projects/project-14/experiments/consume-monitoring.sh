#!/usr/bin/env bash

set -u
set -o pipefail

umask 077

APP_ROOT=$(
    cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." &&
    pwd -P
) || exit 5

report_file=$(mktemp) || exit 5

trap 'rm -f -- "$report_file"' EXIT

"$APP_ROOT/bin/apimon" run \
    --jobs 3 \
    --format json \
    > "$report_file"

status=$?

case "$status" in

    0)
        printf 'All monitored endpoints healthy\n'
        ;;

    1)
        printf \
            'Warning: degraded endpoint behavior detected\n'
        ;;

    2)
        printf \
            'Incident review required: confirmed endpoint failure\n'
        ;;

    3)
        printf \
            'Assessment incomplete: investigate monitoring access\n'
        ;;

    4)
        printf \
            'Monitoring configuration requires correction\n' \
            >&2

        exit 4
        ;;

    5)
        printf \
            'Internal monitoring failure\n' >&2

        exit 5
        ;;

    130|143)
        printf \
            'Monitoring execution interrupted\n' >&2

        exit "$status"
        ;;

    *)
        printf \
            'Unexpected monitoring status: %s\n' \
            "$status" >&2

        exit 5
        ;;
esac

if ! jq -e '
    .schema_version == 1
    and (.summary | type == "object")
    and (.endpoints | type == "array")
' "$report_file" >/dev/null
then
    printf 'Monitoring report invalid\n' >&2

    exit 5
fi

jq -r '

    .endpoints[]

    | select(.state != "HEALTHY")

    | "\(.id): \(.state) (\(.reason))"

' "$report_file"

exit "$status"
