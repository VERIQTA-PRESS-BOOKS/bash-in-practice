#!/usr/bin/env bash

set -o pipefail
umask 077

PROJECT=$(
    cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")/.." &&
    pwd -P
) || exit 4

REPORT=$(mktemp) || exit 4

trap 'rm -f -- "$REPORT"' EXIT

"$PROJECT/bin/auditctl" run \
    "$@" > "$REPORT"

status=$?

case $status in
    0|1|2)
        jq -e '
            .schema_version == 1 and
            (.servers | type == "array")
        ' "$REPORT" >/dev/null || {
            printf 'Invalid audit report\n' >&2
            exit 4
        }
        ;;

    3)
        printf 'Audit configuration rejected\n' >&2
        exit 3
        ;;

    4)
        printf 'Audit execution failed\n' >&2
        exit 4
        ;;

    *)
        printf 'Unexpected audit status: %s\n' \
            "$status" >&2

        exit 4
        ;;
esac

case $status in
    0)
        printf 'Infrastructure audit accepted\n'
        ;;

    1)
        printf 'Confirmed infrastructure policy violations\n'
        ;;

    2)
        printf 'Infrastructure evidence incomplete\n'
        ;;
esac

jq -r '
    .servers[] |
    select(
        .audit.state != "PASS" or
        .audit.complete != true
    ) |
    [
        .server.id,
        .collection.state,
        .audit.state
    ] |
    @tsv
' "$REPORT" || exit 4

exit "$status"
