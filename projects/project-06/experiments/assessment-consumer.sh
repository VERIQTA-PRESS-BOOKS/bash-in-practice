#!/usr/bin/env bash

script_dir=$(
    cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")" &&
    pwd -P
) || exit 3

project_dir=$(dirname -- "$script_dir")

application="$project_dir/bin/opsctl"

result=$(
    "$application" --format json disk check \
        --path / \
        --threshold 80
)

status=$?

case $status in
    0)
        printf 'Filesystem assessment passed\n'
        ;;
    1)
        printf 'Filesystem requires investigation\n' >&2
        ;;
    2)
        printf 'Incorrect application invocation\n' >&2
        exit 2
        ;;
    3)
        printf 'Required resource unavailable\n' >&2
        exit 3
        ;;
    *)
        printf 'Unexpected application failure\n' >&2
        exit 4
        ;;
esac

usage=$(jq -er '.usage_percent' <<< "$result") ||
    exit 4

printf 'Observed utilization: %s%%\n' "$usage"

exit "$status"
