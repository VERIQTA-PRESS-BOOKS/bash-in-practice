#!/usr/bin/env bash

set -o pipefail
umask 077

PROJECT=$(
    cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")/.." &&
    pwd -P
) || exit 3

report="$PROJECT/reports/deployment-gate.json"

"$PROJECT/bin/configctl" scan \
    "$PROJECT/policies/production.json" \
    "$PROJECT/lab" \
    > "$report"

status=$?

case $status in
    0)
        printf 'Configuration gate passed\n'
        ;;

    1)
        printf 'Deployment blocked: policy violations\n' >&2
        ;;

    4)
        printf 'Deployment blocked: inspection failure\n' >&2
        ;;

    *)
        printf 'Deployment blocked: status %s\n' \
            "$status" >&2
        ;;
esac

exit "$status"
